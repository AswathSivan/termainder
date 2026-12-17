#!/usr/bin/env bats
# Integration tests: the real plugin runs in zsh with stubbed macOS tools.

setup() {
  export TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/no-config"  # never read a real config file
  export TERMAINDER_STATE_DIR="$BATS_TEST_TMPDIR/state"  # never touch the real history
  export TERMAINDER_SOUND_DIR="$BATS_TEST_TMPDIR/sounds"  # never read the real ~/Library/Sounds
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  PLUGIN="$ROOT/plugin/termainder.plugin.zsh"
  unset TERMAINDER_FOCUS TERMAINDER_SHOW_COMMAND TERMAINDER_THRESHOLD TERMAINDER_IGNORE TERMAINDER_ALWAYS TERMAINDER_SOUND TERMAINDER_SOUND_DONE TERMAINDER_SOUND_FAIL TERMAINDER_SOUND_ATTENTION TERMAINDER_BACKEND

  STUBS="$BATS_TEST_TMPDIR/stubs"
  CALLS="$BATS_TEST_TMPDIR/calls"
  mkdir -p "$STUBS"
  printf '#!/bin/sh\nprintf "%%s\\n" "$@" >> "%s"\n' "$CALLS" > "$STUBS/osascript"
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

# run_hooks <exit_status> <command>: simulate one command cycle, then wait for the notifier.
run_hooks() {
  run zsh -f -c '
    source "$1"
    for f in $preexec_functions; do $f "$3"; done
    (exit $2)
    for f in $precmd_functions; do $f; done
    while kill -0 "$_termainder_pid" 2>/dev/null; do sleep 0.05; done
  ' _ "$PLUGIN" "$1" "$2"
}

@test "registers hooks without removing existing ones; ours runs first in precmd" {
  run zsh -f -c '
    precmd() { :; }
    precmd_functions=(other_precmd)
    source "$1"
    echo "${precmd_functions[*]}"
    echo "${preexec_functions[*]}"
  ' _ "$PLUGIN"
  [ "${lines[0]}" = "_termainder_precmd other_precmd" ]
  [ "${lines[1]}" = "_termainder_preexec" ]
}

@test "sourcing twice does not register the hooks twice" {
  run zsh -f -c 'source "$1"; source "$1"; echo "${precmd_functions[*]}"' _ "$PLUGIN"
  [ "$output" = "_termainder_precmd" ]
}

@test "notifies with the real exit status when away" {
  TERMAINDER_THRESHOLD=0 run_hooks 3 "make build"
  grep -qx '❌ Failed' "$CALLS"
  grep -qx 'make · exit 3 · 0s' "$CALLS"
}

@test "notifies success when away" {
  TERMAINDER_THRESHOLD=0 run_hooks 0 "make build"
  grep -qx '✅ Finished' "$CALLS"
}

@test "does not notify below the threshold" {
  run_hooks 0 "make build"
  [ ! -e "$CALLS" ]
}

@test "does not notify for an ignored program" {
  TERMAINDER_THRESHOLD=0 run_hooks 0 "vim file"
  [ ! -e "$CALLS" ]
}

@test "TERMAINDER_FOCUS=app: does not notify while the terminal app is in front" {
  STUB_BUNDLE=com.mitchellh.ghostty TERMAINDER_FOCUS=app TERMAINDER_THRESHOLD=0 run_hooks 0 "make build"
  [ ! -e "$CALLS" ]
}

@test "notifies in a terminal that cannot report its window, even with its app in front" {
  STUB_BUNDLE=com.mitchellh.ghostty TERMAINDER_THRESHOLD=0 run_hooks 0 "make build"
  [ -e "$CALLS" ]
}

@test "notifies while focused when TERMAINDER_ALWAYS=1" {
  STUB_BUNDLE=com.mitchellh.ghostty TERMAINDER_ALWAYS=1 TERMAINDER_THRESHOLD=0 run_hooks 0 "make build"
  [ -e "$CALLS" ]
}

@test "an empty prompt (no command ran) does not notify" {
  TERMAINDER_THRESHOLD=0 run zsh -f -c '
    source "$1"
    for f in $precmd_functions; do $f; done
  ' _ "$PLUGIN"
  [ ! -e "$CALLS" ]
}

@test "duration is measured between preexec and precmd" {
  TERMAINDER_THRESHOLD=1 run zsh -f -c '
    source "$1"
    for f in $preexec_functions; do $f "slow cmd"; done
    sleep 1
    for f in $precmd_functions; do $f; done
    while kill -0 "$_termainder_pid" 2>/dev/null; do sleep 0.05; done
  ' _ "$PLUGIN"
  grep -Eqx 'slow · [1-3]s' "$CALLS"  # tolerate a slow machine
}

@test "the notification does not block the prompt" {
  printf '#!/bin/sh\nsleep 2\n' > "$STUBS/osascript"
  start=$SECONDS
  TERMAINDER_THRESHOLD=0 run zsh -f -c '
    source "$1"
    for f in $preexec_functions; do $f "cmd"; done
    for f in $precmd_functions; do $f; done
  ' _ "$PLUGIN"
  [ $((SECONDS - start)) -lt 2 ]
}

@test "a successful command plays the done sound" {
  TERMAINDER_THRESHOLD=0 run_hooks 0 "make build"
  grep -qx 'Glass' "$CALLS"
}

@test "a failed command plays the fail sound" {
  TERMAINDER_THRESHOLD=0 run_hooks 3 "make build"
  grep -qx 'Basso' "$CALLS"
}

@test "an empty sound variable silences the notification" {
  TERMAINDER_SOUND_DONE= TERMAINDER_THRESHOLD=0 run_hooks 0 "make build"
  grep -qx '✅ Finished' "$CALLS"
  ! grep -q 'sound name' "$CALLS"
}

@test "the banner hides command arguments by default" {
  TERMAINDER_THRESHOLD=0 run_hooks 0 "curl -H 'Authorization: Bearer SECRET' https://example.com"
  grep -qE '^curl · [0-9]+s$' "$CALLS"
  ! grep -q SECRET "$CALLS"
}

@test "TERMAINDER_SHOW_COMMAND=1 shows the full command in the banner" {
  TERMAINDER_SHOW_COMMAND=1 TERMAINDER_THRESHOLD=0 run_hooks 0 "make build"
  grep -qE '^make build · [0-9]+s$' "$CALLS"
}

# --- the config file -----------------------------------------------------------

@test "settings from the config file apply, and an edit reaches a shell that is already running" {
  export TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/cfg"
  printf 'TERMAINDER_THRESHOLD=100\n' > "$TERMAINDER_CONFIG"; chmod 600 "$TERMAINDER_CONFIG"; touch -t 202601010000 "$TERMAINDER_CONFIG"
  run zsh -f -c '
    source "$1"
    cycle() {
      unset _termainder_pid
      for f in $preexec_functions; do $f "make build"; done
      for f in $precmd_functions; do $f; done
      [[ -n $_termainder_pid ]] && while kill -0 "$_termainder_pid" 2>/dev/null; do sleep 0.05; done
    }
    cycle                                              # threshold 100: no notification
    printf "TERMAINDER_THRESHOLD=0\n" > "$2"; touch -t 202601010001 "$2"
    cycle                                              # the edit applies: a notification
  ' _ "$PLUGIN" "$TERMAINDER_CONFIG"
  [ "$(grep -c '✅ Finished' "$CALLS")" -eq 1 ]
}

@test "a config file others can write is ignored by the plugin too" {
  export TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/cfg"
  printf 'TERMAINDER_THRESHOLD=0\n' > "$TERMAINDER_CONFIG"; chmod 666 "$TERMAINDER_CONFIG"
  run_hooks 0 "make build"
  [ ! -e "$CALLS" ]
}

@test "config settings are loaded as soon as the shell starts, before any command runs" {
  export TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/cfg"
  printf 'TERMAINDER_THRESHOLD=77\n' > "$TERMAINDER_CONFIG"; chmod 600 "$TERMAINDER_CONFIG"
  run zsh -f -c 'source "$1"; echo "$TERMAINDER_THRESHOLD"' _ "$PLUGIN"
  [ "$output" = 77 ]
}

# --- the session store ---------------------------------------------------------------

@test "a command long enough to matter is recorded in the history" {
  TERMAINDER_THRESHOLD=0 run_hooks 0 "make build --jobs 4"
  [ "$(awk -F'\t' '{print $3 "|" $7}' "$TERMAINDER_STATE_DIR/history")" = "0|make build" ]
}

@test "the exit code of a failed command is recorded" {
  TERMAINDER_THRESHOLD=0 run_hooks 3 "make build"
  [ "$(awk -F'\t' '{print $3}' "$TERMAINDER_STATE_DIR/history")" = 3 ]
}

@test "a command under the threshold is not recorded" {
  run_hooks 0 "make build"
  [ ! -e "$TERMAINDER_STATE_DIR/history" ]
}

@test "an ignored program is not recorded" {
  TERMAINDER_THRESHOLD=0 run_hooks 0 "vim notes.txt"
  [ ! -e "$TERMAINDER_STATE_DIR/history" ]
}

@test "a command is recorded even when no notification is sent because you are looking at it" {
  STUB_BUNDLE=com.mitchellh.ghostty TERMAINDER_FOCUS=app TERMAINDER_THRESHOLD=0 run_hooks 0 "make build"
  [ ! -e "$CALLS" ]
  [ -e "$TERMAINDER_STATE_DIR/history" ]
}

@test "TERMAINDER_HISTORY=0 stops recording but not notifying" {
  TERMAINDER_HISTORY=0 TERMAINDER_THRESHOLD=0 run_hooks 0 "make build"
  [ ! -e "$TERMAINDER_STATE_DIR/history" ]
  [ -e "$CALLS" ]
}

@test "secrets on the command line never reach the history" {
  TERMAINDER_THRESHOLD=0 run_hooks 0 'deploy --token abc123SECRET https://u:pw9@host'
  ! grep -q 'abc123SECRET' "$TERMAINDER_STATE_DIR/history"
  ! grep -q 'pw9' "$TERMAINDER_STATE_DIR/history"
}
