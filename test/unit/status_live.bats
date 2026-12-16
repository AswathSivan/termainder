#!/usr/bin/env bats
# One real scan, no stubs: whatever this machine is running, the output must be well formed.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  TERMAINDER="$ROOT/bin/termainder"
}

@test "a real scan of this machine succeeds and prints a table" {
  run "$TERMAINDER" status
  [ "$status" -eq 0 ]
  [[ "$output" == GROUP* || "$output" == *"Nothing is running in a terminal"* ]]
}

@test "a real scan of this machine produces strict JSON with the schema" {
  out="$("$TERMAINDER" status --json)"
  run osascript -l JavaScript -e 'function run(a){var o=JSON.parse(a[0]); if(o.schema!==1||!Array.isArray(o.sessions)) throw new Error("bad shape"); return "ok"}' -- "$out"
  [ "$status" -eq 0 ]
  [ "$output" = ok ]
}
