#!/usr/bin/env bats
# CLI subcommands run for real, with macOS tools stubbed on PATH.

setup() {
  export TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/no-config"  # never read a real config file
  export TERMAINDER_STATE_DIR="$BATS_TEST_TMPDIR/state"  # never touch the real history
  export TERMAINDER_SOUND_DIR="$BATS_TEST_TMPDIR/sounds"  # never read the real ~/Library/Sounds
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  TERMAINDER="$ROOT/bin/termainder"
  unset TERMAINDER_ALWAYS TERMAINDER_FOCUS TERMAINDER_BACKEND TERMAINDER_SOUND TERMAINDER_SOUND_DONE TERMAINDER_SOUND_FAIL TERMAINDER_SOUND_ATTENTION

  STUBS="$BATS_TEST_TMPDIR/stubs"
  CALLS="$BATS_TEST_TMPDIR/calls"
  mkdir -p "$STUBS"
  printf '#!/bin/sh\nprintf "%%s\\n" "$@" >> "%s"\n' "$CALLS" > "$STUBS/osascript"
  for tool in lsappinfo plutil; do printf '#!/bin/sh\n' > "$STUBS/$tool"; done
  chmod +x "$STUBS"/*
  # Stubs only: a PATH without the real tools makes "missing" testable.
  PATH="$STUBS:/usr/bin:/bin"
}

@test "test sends a notification through the backend" {
  run "$TERMAINDER" test
  [ "$status" -eq 0 ]
  grep -q "termainder" "$CALLS"
}

@test "test fails when the backend fails" {
  printf '#!/bin/sh\nexit 1\n' > "$STUBS/osascript"
  run "$TERMAINDER" test
  [ "$status" -eq 1 ]
  [[ "$output" != *"unknown command"* ]]
}

@test "doctor passes when every required tool is present" {
  run "$TERMAINDER" doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"osascript"* ]]
}

@test "doctor fails and names a missing required tool" {
  rm "$STUBS/lsappinfo"
  run env PATH="$STUBS:$BATS_TEST_TMPDIR/empty" /bin/bash "$TERMAINDER" doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"missing"*"lsappinfo"* ]]
}

@test "doctor requires terminal-notifier only when it is the backend" {
  run "$TERMAINDER" doctor
  [ "$status" -eq 0 ]
  TERMAINDER_BACKEND=terminal-notifier run "$TERMAINDER" doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"missing"*"terminal-notifier"* ]]
}

@test "doctor reminds you to run test to check notification permission" {
  run "$TERMAINDER" doctor
  [[ "$output" == *"termainder test"* ]]
}

@test "works when invoked through a symlink" {
  ln -s "$TERMAINDER" "$BATS_TEST_TMPDIR/link"
  run "$BATS_TEST_TMPDIR/link" test
  [ "$status" -eq 0 ]
  grep -q "termainder" "$CALLS"
}

@test "doctor reports each required tool when it is missing" {
  for tool in osascript lsappinfo plutil; do
    mv "$STUBS/$tool" "$BATS_TEST_TMPDIR/$tool.bak"
    run env PATH="$STUBS:$BATS_TEST_TMPDIR/empty" /bin/bash "$TERMAINDER" doctor
    [ "$status" -eq 1 ]
    [[ "$output" == *"missing  $tool"* ]]
    mv "$BATS_TEST_TMPDIR/$tool.bak" "$STUBS/$tool"
  done
}

@test "test uses terminal-notifier when it is the backend" {
  printf '#!/bin/sh\nprintf "%%s\\n" "$@" >> "%s"\n' "$CALLS" > "$STUBS/terminal-notifier"
  chmod +x "$STUBS/terminal-notifier"
  TERMAINDER_BACKEND=terminal-notifier run "$TERMAINDER" test
  [ "$status" -eq 0 ]
  grep -qx -- '-title' "$CALLS"
}

@test "test plays the done sound" {
  run "$TERMAINDER" test
  grep -qx 'Glass' "$CALLS"
}

@test "doctor tells you which macOS notification settings to check" {
  run "$TERMAINDER" doctor
  [[ "$output" == *"Script Editor"* ]]
  [[ "$output" == *"Persistent"* ]]
}

# --- termainder notify: for any script, tool or agent ----------------------

# Terminal.app is in front and its selected tab reports $STUB_TTY; we run on ttys001.
focused_stubs() {
  printf '#!/bin/sh\necho ttys001\n' > "$STUBS/ps"
  cat > "$STUBS/lsappinfo" <<'STUB'
#!/bin/sh
case "$1" in
  front) echo "ASN:0x0-0x1:" ;;
  info) echo "\"CFBundleIdentifier\"=\"com.apple.Terminal\"" ;;
esac
STUB
  cat > "$STUBS/osascript" <<STUB
#!/bin/sh
printf '%s\\n' "\$@" >> "$CALLS"
case "\$*" in *"selected tab"*) echo "\$STUB_TTY" ;; esac
STUB
  chmod +x "$STUBS"/*
}

@test "notify sends a Finished banner with the message and the done sound" {
  run "$TERMAINDER" notify "build finished"
  [ "$status" -eq 0 ]
  grep -qx '✅ Finished' "$CALLS"
  grep -qx 'build finished' "$CALLS"
  grep -qx 'Glass' "$CALLS"
}

@test "notify --event fail uses the failed title and sound" {
  run "$TERMAINDER" notify --event fail "deploy failed"
  grep -qx '❌ Failed' "$CALLS"
  grep -qx 'Basso' "$CALLS"
}

@test "notify --event attention uses the needs-you title and sound" {
  run "$TERMAINDER" notify --event attention "input needed"
  grep -qx '🔔 Needs you' "$CALLS"
  grep -qx 'Ping' "$CALLS"
}

@test "notify --title overrides the title" {
  run "$TERMAINDER" notify --title "backup" "uploaded 2 GB"
  grep -qx 'backup' "$CALLS"
  ! grep -qx '✅ Finished' "$CALLS"
}

@test "notify joins several words into one message" {
  run "$TERMAINDER" notify build is done
  grep -qx 'build is done' "$CALLS"
}

@test "notify without a message exits 2 with usage" {
  run "$TERMAINDER" notify
  [ "$status" -eq 2 ]
  [[ "$output" == *"usage: termainder notify"* ]]
  [ ! -e "$CALLS" ]
}

@test "notify with a blank message exits 2" {
  run "$TERMAINDER" notify "   "
  [ "$status" -eq 2 ]
  [[ "$output" == *"usage: termainder notify"* ]]
}

@test "notify with an unknown event exits 2" {
  run "$TERMAINDER" notify --event bogus "x"
  [ "$status" -eq 2 ]
  [[ "$output" == *"usage: termainder notify"* ]]
  [ ! -e "$CALLS" ]
}

@test "notify with an unknown option exits 2" {
  run "$TERMAINDER" notify --bogus "x"
  [ "$status" -eq 2 ]
  [[ "$output" == *"usage: termainder notify"* ]]
}

@test "notify --event without a value exits 2" {
  run "$TERMAINDER" notify --event
  [ "$status" -eq 2 ]
  [[ "$output" == *"usage: termainder notify"* ]]
}

@test "notify -- lets a message start with a dash" {
  run "$TERMAINDER" notify -- "--looks like an option"
  [ "$status" -eq 0 ]
  grep -qxF -- '--looks like an option' "$CALLS"
}

@test "notify passes a hostile message as an argument, never in the script" {
  run "$TERMAINDER" notify '"; do shell script "touch /tmp/pwned" --'
  grep -qxF '"; do shell script "touch /tmp/pwned" --' "$CALLS"
  [ -z "$(sed '/^--$/q' "$CALLS" | grep pwned || true)" ]
}

@test "notify cuts a long multi-line message to one short line" {
  long="$(printf 'x%.0s' {1..200})"
  run "$TERMAINDER" notify "first
$long"
  line="$(grep -F 'first x' "$CALLS")"
  [ "${#line}" -eq 80 ]
}

@test "notify stays quiet when you are in the tab it ran from" {
  focused_stubs
  STUB_TTY=/dev/ttys001 run "$TERMAINDER" notify "done"
  [ "$status" -eq 0 ]
  [ -z "$(grep 'Finished' "$CALLS" || true)" ]
}

@test "notify still notifies when another window of the same terminal is in front" {
  focused_stubs
  STUB_TTY=/dev/ttys009 run "$TERMAINDER" notify "done"
  grep -qx '✅ Finished' "$CALLS"
}

@test "notify --always notifies even in the tab it ran from" {
  focused_stubs
  STUB_TTY=/dev/ttys001 run "$TERMAINDER" notify --always "done"
  grep -qx '✅ Finished' "$CALLS"
}

@test "notify respects TERMAINDER_ALWAYS=1" {
  focused_stubs
  STUB_TTY=/dev/ttys001 TERMAINDER_ALWAYS=1 run "$TERMAINDER" notify "done"
  grep -qx '✅ Finished' "$CALLS"
}

@test "notify honors a silenced sound" {
  TERMAINDER_SOUND_DONE= run "$TERMAINDER" notify "x"
  grep -qx '✅ Finished' "$CALLS"
  ! grep -q 'sound name' "$CALLS"
}

# --- the config file ---------------------------------------------------------

@test "notify uses settings from the config file" {
  printf 'TERMAINDER_SOUND_DONE=Hero\n' > "$BATS_TEST_TMPDIR/cfg"; chmod 600 "$BATS_TEST_TMPDIR/cfg"
  TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/cfg" run "$TERMAINDER" notify "x"
  grep -qx Hero "$CALLS"
}

@test "an environment variable beats the config file" {
  printf 'TERMAINDER_SOUND_DONE=Hero\n' > "$BATS_TEST_TMPDIR/cfg"; chmod 600 "$BATS_TEST_TMPDIR/cfg"
  TERMAINDER_SOUND_DONE=Basso TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/cfg" run "$TERMAINDER" notify "x"
  grep -qx Basso "$CALLS"
  ! grep -qx Hero "$CALLS"
}

@test "doctor says when there is no config file" {
  run "$TERMAINDER" doctor
  [[ "$output" == *"no config file"* ]]
}

@test "doctor shows the config file in use" {
  printf 'TERMAINDER_THRESHOLD=5\n' > "$BATS_TEST_TMPDIR/cfg"; chmod 600 "$BATS_TEST_TMPDIR/cfg"
  TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/cfg" run "$TERMAINDER" doctor
  [[ "$output" == *"config"*"$BATS_TEST_TMPDIR/cfg"* ]]
  [[ "$output" != *"ignored"* ]]
}

@test "doctor warns that a config file others can write is being ignored, and how to fix it" {
  printf 'TERMAINDER_THRESHOLD=5\n' > "$BATS_TEST_TMPDIR/cfg"; chmod 666 "$BATS_TEST_TMPDIR/cfg"
  TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/cfg" run "$TERMAINDER" doctor
  [[ "$output" == *ignored* ]]
  [[ "$output" == *"chmod 600"* ]]
}

# --- history ---------------------------------------------------------------------------

@test "history clear removes the stored history" {
  mkdir -p "$TERMAINDER_STATE_DIR"
  printf '1000000\t5\t0\tttys1\tTerminal\tp\tmake\n' > "$TERMAINDER_STATE_DIR/history"
  run "$TERMAINDER" history clear
  [ "$status" -eq 0 ]
  [ ! -e "$TERMAINDER_STATE_DIR/history" ]
  [[ "$output" == *"history cleared"* ]]
}

@test "history with an unknown action exits 2 with usage" {
  run "$TERMAINDER" history bogus
  [ "$status" -eq 2 ]
  [[ "$output" == *"usage: termainder history clear"* ]]
}

@test "doctor says there is no history yet" {
  run "$TERMAINDER" doctor
  [[ "$output" == *"no history yet"* ]]
}

@test "doctor shows the history file and how many entries it holds" {
  mkdir -p "$TERMAINDER_STATE_DIR"; chmod 700 "$TERMAINDER_STATE_DIR"
  printf '%s\t5\t0\tttys1\tTerminal\tp\tmake\n' "$(date +%s)" > "$TERMAINDER_STATE_DIR/history"; chmod 600 "$TERMAINDER_STATE_DIR/history"
  run "$TERMAINDER" doctor
  [[ "$output" == *"history"*"(1 entries)"* ]]
}

@test "doctor says when history is switched off" {
  TERMAINDER_HISTORY=0 run "$TERMAINDER" doctor
  [[ "$output" == *"history is off"* ]]
}

@test "doctor warns when the history folder can be read by others, and how to fix it" {
  mkdir -p "$TERMAINDER_STATE_DIR"; chmod 755 "$TERMAINDER_STATE_DIR"
  printf '%s\t5\t0\tttys1\tTerminal\tp\tmake\n' "$(date +%s)" > "$TERMAINDER_STATE_DIR/history"
  run "$TERMAINDER" doctor
  [[ "$output" == *warning*history*"chmod 700"* ]]
}
