#!/usr/bin/env bats

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  unset TERMAINDER_THRESHOLD TERMAINDER_IGNORE TERMAINDER_ALWAYS
  # shellcheck source=lib/decision.zsh
  source "$ROOT/lib/decision.zsh"
}

# should_notify <duration_seconds> <exit_status> <command> <focused: 0|1>

@test "notifies for a long command when the terminal is not focused" {
  run should_notify 30 0 "make build" 0
  [ "$status" -eq 0 ]
}

@test "notifies on failure too" {
  run should_notify 30 1 "make build" 0
  [ "$status" -eq 0 ]
}

@test "skips a command shorter than the default 10 second threshold" {
  run should_notify 9 0 "make build" 0
  [ "$status" -eq 1 ]
}

@test "notifies at exactly the threshold" {
  run should_notify 10 0 "make build" 0
  [ "$status" -eq 0 ]
}

@test "TERMAINDER_THRESHOLD overrides the threshold" {
  TERMAINDER_THRESHOLD=60 run should_notify 30 0 "make build" 0
  [ "$status" -eq 1 ]
}

@test "skips when the terminal is focused" {
  run should_notify 30 0 "make build" 1
  [ "$status" -eq 1 ]
}

@test "TERMAINDER_ALWAYS=1 notifies even when focused" {
  TERMAINDER_ALWAYS=1 run should_notify 30 0 "make build" 1
  [ "$status" -eq 0 ]
}

@test "skips interactive programs in the default ignore list" {
  for cmd in vim less ssh top; do
    run should_notify 30 0 "$cmd" 0
    [ "$status" -eq 1 ]
  done
}

@test "ignore matches the program name, not its arguments or path" {
  run should_notify 30 0 "vim -O a b" 0
  [ "$status" -eq 1 ]
  run should_notify 30 0 "/usr/bin/less file" 0
  [ "$status" -eq 1 ]
}

@test "ignore does not match a different program sharing a prefix" {
  run should_notify 30 0 "vimdiff a b" 0
  [ "$status" -eq 0 ]
}

@test "ignore does not match when the ignored name is only an argument" {
  run should_notify 30 0 "git commit -m vim" 0
  [ "$status" -eq 0 ]
}

@test "TERMAINDER_IGNORE replaces the default list" {
  TERMAINDER_IGNORE="make" run should_notify 30 0 "make build" 0
  [ "$status" -eq 1 ]
  TERMAINDER_IGNORE="make" run should_notify 30 0 "vim" 0
  [ "$status" -eq 0 ]
}

@test "an ignored command stays ignored when TERMAINDER_ALWAYS=1" {
  TERMAINDER_ALWAYS=1 run should_notify 30 0 "vim" 1
  [ "$status" -eq 1 ]
}

@test "skips on a non-numeric duration instead of erroring" {
  run should_notify "" 0 "make build" 0
  [ "$status" -eq 1 ]
}

@test "a non-numeric threshold falls back to 10 without printing errors" {
  TERMAINDER_THRESHOLD=10s run should_notify 12 0 "make build" 0
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  TERMAINDER_THRESHOLD=10s run should_notify 5 0 "make build" 0
  [ "$status" -eq 1 ]
  [ -z "$output" ]
}

@test "stays quiet when you ended it yourself with Ctrl-C (exit 130)" {
  run should_notify 30 130 "make build" 0
  [ "$status" -eq 1 ]
}

@test "still notifies for a kill from outside (exit 143 or 137)" {
  run should_notify 30 143 "make build" 0
  [ "$status" -eq 0 ]
  run should_notify 30 137 "make build" 0
  [ "$status" -eq 0 ]
}
