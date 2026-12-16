#!/usr/bin/env bats
# CLI subcommands run for real, with macOS tools stubbed on PATH.

setup() {
  export TERMAINDER_SOUND_DIR="$BATS_TEST_TMPDIR/sounds"  # never read the real ~/Library/Sounds
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  TERMAINDER="$ROOT/bin/termainder"
  unset TERMAINDER_BACKEND TERMAINDER_SOUND TERMAINDER_SOUND_DONE TERMAINDER_SOUND_FAIL TERMAINDER_SOUND_ATTENTION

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
