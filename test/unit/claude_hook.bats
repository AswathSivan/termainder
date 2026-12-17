#!/usr/bin/env bats

setup() {
  export TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/no-config"  # never read a real config file
  export TERMAINDER_STATE_DIR="$BATS_TEST_TMPDIR/state"  # never touch the real history
  export TERMAINDER_SOUND_DIR="$BATS_TEST_TMPDIR/sounds"  # never read the real ~/Library/Sounds
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  HOOK="$ROOT/integrations/claude-code/termainder-hook"
  unset TERMAINDER_FOCUS TERMAINDER_THRESHOLD TERMAINDER_IGNORE TERMAINDER_ALWAYS TERMAINDER_SOUND TERMAINDER_SOUND_DONE TERMAINDER_SOUND_FAIL TERMAINDER_SOUND_ATTENTION TERMAINDER_BACKEND
  export TMPDIR="$BATS_TEST_TMPDIR/tmp"
  mkdir -p "$TMPDIR"

  STUBS="$BATS_TEST_TMPDIR/stubs"
  CALLS="$BATS_TEST_TMPDIR/calls"
  mkdir -p "$STUBS"
  printf '#!/bin/sh\nprintf "%%s\\n" "$@" >> "%s"\n' "$CALLS" > "$STUBS/osascript"
  printf '#!/bin/sh\necho "??"\n' > "$STUBS/ps"
  cat > "$STUBS/lsappinfo" <<'STUB'
#!/bin/sh
case "$1" in
  front) echo "ASN:0x0-0x1:" ;;
  info) echo "\"CFBundleIdentifier\"=\"${STUB_BUNDLE:-com.apple.Safari}\"" ;;
esac
STUB
  chmod +x "$STUBS"/*
  PATH="$STUBS:$PATH"
}

# hook <json>: pipe an event into the hook.
hook() { printf '%s' "$1" | "$HOOK"; }

start_file() { echo "$TMPDIR/termainder-$1"; }

@test "UserPromptSubmit records the start time and does not notify" {
  run hook '{"hook_event_name":"UserPromptSubmit","session_id":"s1"}'
  [ "$status" -eq 0 ]
  [[ "$(cat "$(start_file s1)")" =~ ^[0-9]+$ ]]
  [ ! -e "$CALLS" ]
}

@test "Stop notifies with project name and turn duration when away" {
  echo $(( $(date +%s) - 20 )) > "$(start_file s1)"
  run hook '{"hook_event_name":"Stop","session_id":"s1","cwd":"/Users/x/my proj"}'
  [ "$status" -eq 0 ]
  grep -qx '✅ Claude Code finished' "$CALLS"
  grep -Eqx 'my proj · 2[0-9]s' "$CALLS"  # tolerate clock ticks and a slow machine
  [ ! -e "$(start_file s1)" ]
}

@test "Stop below the threshold does not notify" {
  date +%s > "$(start_file s1)"
  run hook '{"hook_event_name":"Stop","session_id":"s1","cwd":"/x/p"}'
  [ ! -e "$CALLS" ]
}

@test "Stop with no recorded start does not notify" {
  run hook '{"hook_event_name":"Stop","session_id":"s1","cwd":"/x/p"}'
  [ "$status" -eq 0 ]
  [ ! -e "$CALLS" ]
}

@test "Stop while you are in Claude's own tab does not notify" {
  tab_stubs
  echo $(( $(date +%s) - 20 )) > "$(start_file s1)"
  STUB_BUNDLE=com.apple.Terminal STUB_TTY=/dev/ttys001 run hook '{"hook_event_name":"Stop","session_id":"s1","cwd":"/x/p"}'
  [ -z "$(grep 'Claude Code' "$CALLS" || true)" ]
}

@test "Stop notifies when another window of the same terminal is in front" {
  tab_stubs
  echo $(( $(date +%s) - 20 )) > "$(start_file s1)"
  STUB_BUNDLE=com.apple.Terminal STUB_TTY=/dev/ttys009 run hook '{"hook_event_name":"Stop","session_id":"s1","cwd":"/x/p"}'
  grep -qx '✅ Claude Code finished' "$CALLS"
}

@test "Notification notifies immediately, ignoring the duration threshold" {
  run hook '{"hook_event_name":"Notification","session_id":"s1","message":"Claude needs your permission to use Bash"}'
  grep -qx '🔔 Claude Code needs you' "$CALLS"
  grep -qx 'Claude needs your permission to use Bash' "$CALLS"
}

@test "Notification in a terminal that cannot report its window still notifies" {
  STUB_BUNDLE=com.mitchellh.ghostty run hook '{"hook_event_name":"Notification","session_id":"s1","message":"m"}'
  grep -qx '🔔 Claude Code needs you' "$CALLS"
}

@test "TERMAINDER_FOCUS=app: Notification stays quiet while the terminal app is in front" {
  STUB_BUNDLE=com.mitchellh.ghostty TERMAINDER_FOCUS=app run hook '{"hook_event_name":"Notification","session_id":"s1","message":"m"}'
  [ ! -e "$CALLS" ]
}

@test "the hook finds its terminal further up the process chain" {
  cat > "$STUBS/ps" <<'STUB'
#!/bin/sh
# Any starting pid has no tty; its parent (90) is on ttys001.
field=$2; pid=$4
case "$pid" in
  90) [ "$field" = tty= ] && echo ttys001 || echo 1 ;;
  *)  [ "$field" = tty= ] && echo '??' || echo 90 ;;
esac
STUB
  cat > "$STUBS/osascript" <<STUB
#!/bin/sh
printf '%s\n' "\$@" >> "$CALLS"
case "\$*" in *"selected tab"*) echo "\$STUB_TTY" ;; esac
STUB
  STUB_BUNDLE=com.apple.Terminal STUB_TTY=/dev/ttys001 run hook '{"hook_event_name":"Notification","session_id":"s1","message":"m"}'
  [ -z "$(grep 'needs you' "$CALLS" || true)" ]
  STUB_BUNDLE=com.apple.Terminal STUB_TTY=/dev/ttys002 run hook '{"hook_event_name":"Notification","session_id":"s1","message":"m"}'
  grep -q 'needs you' "$CALLS"
}

@test "a hostile Notification message is passed as an argument, never in the script" {
  run hook '{"hook_event_name":"Notification","session_id":"s1","message":"\"; do shell script \"touch /tmp/pwned\" --"}'
  grep -qxF '"; do shell script "touch /tmp/pwned" --' "$CALLS"
  # Everything up to the first bare "--" is the AppleScript; the message must not be in it.
  [ -z "$(sed '/^--$/q' "$CALLS" | grep pwned || true)" ]
}

@test "a session id that is not a plain token is rejected (no path traversal)" {
  run hook '{"hook_event_name":"UserPromptSubmit","session_id":"../evil"}'
  [ "$status" -eq 0 ]
  [ -z "$(ls "$TMPDIR")" ]
  [ ! -e "$BATS_TEST_TMPDIR/evil" ]
}

@test "garbage input and unknown events exit 0 without notifying" {
  run hook 'not json'
  [ "$status" -eq 0 ]
  run hook '{"hook_event_name":"PreToolUse","session_id":"s1"}'
  [ "$status" -eq 0 ]
  [ ! -e "$CALLS" ]
}

# Terminal.app is frontmost and its selected tab reports $STUB_TTY; claude runs on ttys001.
tab_stubs() {
  printf '#!/bin/sh\necho ttys001\n' > "$STUBS/ps"
  cat > "$STUBS/osascript" <<STUB
#!/bin/sh
printf '%s\n' "\$@" >> "$CALLS"
case "\$*" in *"selected tab"*) echo "\$STUB_TTY" ;; esac
STUB
}

@test "tab-level: staying in claude's own tab (tty from ps) does not notify" {
  tab_stubs
  STUB_BUNDLE=com.apple.Terminal STUB_TTY=/dev/ttys001 run hook '{"hook_event_name":"Notification","session_id":"s1","message":"m"}'
  ! grep -q 'needs you' "$CALLS"
}

@test "tab-level: another tab selected notifies" {
  tab_stubs
  STUB_BUNDLE=com.apple.Terminal STUB_TTY=/dev/ttys002 run hook '{"hook_event_name":"Notification","session_id":"s1","message":"m"}'
  grep -q 'needs you' "$CALLS"
}

@test "a garbage start file exits 0 quietly without notifying" {
  printf 'oops' > "$(start_file s1)"
  run hook '{"hook_event_name":"Stop","session_id":"s1","cwd":"/x/p"}'
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ ! -e "$CALLS" ]
}

@test "start-file content is never evaluated as code" {
  printf '%s' 'HOME[$(touch "'"$BATS_TEST_TMPDIR"'/pwned")]' > "$(start_file s1)"
  run hook '{"hook_event_name":"Stop","session_id":"s1","cwd":"/x/p"}'
  [ "$status" -eq 0 ]
  [ ! -e "$BATS_TEST_TMPDIR/pwned" ]
}

@test "Stop plays the done sound" {
  echo $(( $(date +%s) - 20 )) > "$(start_file s1)"
  run hook '{"hook_event_name":"Stop","session_id":"s1","cwd":"/x/p"}'
  grep -qx 'Glass' "$CALLS"
}

@test "Notification plays the attention sound" {
  run hook '{"hook_event_name":"Notification","session_id":"s1","message":"m"}'
  grep -qx 'Ping' "$CALLS"
}

@test "TERMAINDER_SOUND_ATTENTION overrides the attention sound" {
  TERMAINDER_SOUND_ATTENTION=Hero run hook '{"hook_event_name":"Notification","session_id":"s1","message":"m"}'
  grep -qx 'Hero' "$CALLS"
  ! grep -qx 'Ping' "$CALLS"
}

@test "the hook uses settings from the config file" {
  export TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/cfg"
  printf 'TERMAINDER_SOUND_ATTENTION=Hero\n' > "$TERMAINDER_CONFIG"; chmod 600 "$TERMAINDER_CONFIG"
  run hook '{"hook_event_name":"Notification","session_id":"s1","message":"m"}'
  grep -qx 'Hero' "$CALLS"
}
