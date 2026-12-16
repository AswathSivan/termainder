#!/usr/bin/env bats
# Integration tests: the real plugin runs in zsh with stubbed macOS tools.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  PLUGIN="$ROOT/plugin/termainder.plugin.zsh"
  unset TERMAINDER_THRESHOLD TERMAINDER_IGNORE TERMAINDER_ALWAYS TERMAINDER_SOUND TERMAINDER_BACKEND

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
  grep -qx 'make build · exit 3 · 0s' "$CALLS"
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

@test "does not notify while the terminal is focused" {
  STUB_BUNDLE=com.mitchellh.ghostty TERMAINDER_THRESHOLD=0 run_hooks 0 "make build"
  [ ! -e "$CALLS" ]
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
  grep -Eqx 'slow cmd · [1-3]s' "$CALLS"  # tolerate a slow machine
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
