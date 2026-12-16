#!/usr/bin/env bats

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  TERMAINDER="$ROOT/bin/termainder"
}

@test "termainder is executable" {
  [ -x "$TERMAINDER" ]
}

@test "termainder --version prints a semantic version" {
  run "$TERMAINDER" --version
  [ "$status" -eq 0 ]
  [[ "$output" =~ ^termainder\ [0-9]+\.[0-9]+\.[0-9]+$ ]]
}

@test "termainder with an unknown command exits 2 with a usage message" {
  run "$TERMAINDER" no-such-command
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown command"* ]]
}
