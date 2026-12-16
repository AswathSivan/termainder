#!/usr/bin/env bats
# A release is consistent: the version the tool reports, the changelog and its links agree.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  CHANGELOG="$ROOT/CHANGELOG.md"
  REPO="https://github.com/AswathSivan/termainder"
}

# latest: the newest released version in the changelog (not Unreleased).
latest() {
  grep -m1 -E '^## \[[0-9]+\.[0-9]+\.[0-9]+\] - ' "$CHANGELOG" | sed -E 's/^## \[([^]]+)\].*/\1/'
}

@test "the changelog has an Unreleased section" {
  grep -qx '## \[Unreleased\]' "$CHANGELOG"
}

@test "the changelog has a released version" {
  [ -n "$(latest)" ]
}

@test "every release heading carries an ISO date" {
  bad="$(grep -E '^## \[[0-9]+\.[0-9]+\.[0-9]+\]' "$CHANGELOG" | grep -vE '^## \[[0-9]+\.[0-9]+\.[0-9]+\] - [0-9]{4}-[0-9]{2}-[0-9]{2}$' || true)"
  [ -z "$bad" ] || { echo "bad heading: $bad"; return 1; }
  [ -n "$(latest)" ]
}

@test "termainder --version matches the newest release in the changelog" {
  v="$(latest)"
  [ -n "$v" ]
  run "$ROOT/bin/termainder" --version
  [ "$status" -eq 0 ]
  [ "$output" = "termainder $v" ]
}

@test "every release has a link at the bottom of the changelog" {
  versions="$(grep -oE '^## \[[0-9]+\.[0-9]+\.[0-9]+\]' "$CHANGELOG" | tr -d '#[] ')"
  [ -n "$versions" ]
  for v in $versions; do
    grep -qF "[$v]: $REPO/" "$CHANGELOG" || { echo "no link for $v"; return 1; }
  done
}

@test "the Unreleased link compares from the newest release" {
  v="$(latest)"
  [ -n "$v" ]
  grep -qxF "[Unreleased]: $REPO/compare/v$v...HEAD" "$CHANGELOG"
}
