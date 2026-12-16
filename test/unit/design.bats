#!/usr/bin/env bats
# The design record: the window mock-up is self-contained and holds no personal data.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  MOCKUP="$ROOT/docs/design/window-mockup.html"
  SPEC="$ROOT/docs/design/WINDOW_SPEC.md"
}

@test "the window mock-up exists" {
  [ -f "$MOCKUP" ]
}

@test "the mock-up is a complete HTML page with a title" {
  grep -qi '<!doctype html>' "$MOCKUP"
  grep -q '<title>' "$MOCKUP"
}

@test "the mock-up loads nothing from the network" {
  [ -f "$MOCKUP" ]
  run grep -Eio '(src|href)="https?://[^"]*"|@import|url\(["'"'"']?https?://|<link[^>]+stylesheet' "$MOCKUP"
  [ "$status" -eq 1 ] || { echo "found: $output"; return 1; }
}

@test "the mock-up contains no email addresses or home folders" {
  [ -f "$MOCKUP" ]
  run grep -Eio '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}|/Users/[A-Za-z]+' "$MOCKUP"
  [ "$status" -eq 1 ] || { echo "found: $output"; return 1; }
}

@test "the data spec exists" {
  [ -f "$SPEC" ]
}

@test "the data spec names each source of information and how sure we are" {
  [ -f "$SPEC" ]
  for word in "Scanner" "Hook" "Adapter" "Heuristic"; do
    grep -q "$word" "$SPEC" || { echo "missing: $word"; return 1; }
  done
}

@test "the data spec is linked from the roadmap" {
  grep -q 'design/WINDOW_SPEC.md' "$ROOT/docs/ROADMAP.md"
}

@test "the data spec records decisions, and no open questions remain" {
  grep -q '^## Decisions' "$SPEC"
  ! grep -q '^## Open questions' "$SPEC"
}

@test "the data spec says the config file is read as data and never sourced" {
  grep -qi 'never `source`' "$SPEC"
}

@test "the data spec separates config from state" {
  grep -q 'XDG_CONFIG_HOME' "$SPEC"
  grep -q 'Application Support' "$SPEC"
}
