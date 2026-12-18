#!/usr/bin/env bats
# The Homebrew formula: generated for a release, and the install layout it describes works.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  MAKE="$ROOT/packaging/homebrew/make-formula"
  SHA="$(printf 'a%.0s' {1..64})"
}

@test "make-formula is executable" {
  [ -x "$MAKE" ]
}

@test "the formula for a release is valid Ruby and names the release tarball and its checksum" {
  run "$MAKE" 0.2.0 "$SHA"
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" > "$BATS_TEST_TMPDIR/termainder.rb"
  ruby -c "$BATS_TEST_TMPDIR/termainder.rb"
  [[ "$output" == *"class Termainder < Formula"* ]]
  [[ "$output" == *'url "https://github.com/AswathSivan/termainder/archive/refs/tags/v0.2.0.tar.gz"'* ]]
  [[ "$output" == *"sha256 \"$SHA\""* ]]
  [[ "$output" == *'license "MIT"'* ]]
  [[ "$output" == *"depends_on :macos"* ]]
}

@test "the formula keeps files in libexec, so Homebrew does not link our lib folder into its own" {
  run "$MAKE" 0.2.0 "$SHA"
  [[ "$output" == *'libexec.install "bin", "lib", "plugin", "integrations"'* ]]
  [[ "$output" == *'bin.install_symlink libexec/"bin/termainder"'* ]]
  [[ "$output" != *'prefix.install'* ]]
}

@test "the formula tells the user to run setup" {
  run "$MAKE" 0.2.0 "$SHA"
  [[ "$output" == *"termainder setup"* ]]
}

@test "a version or checksum that is not well formed is refused" {
  run "$MAKE" 0.2 "$SHA"
  [ "$status" -eq 2 ]
  run "$MAKE" 0.2.0 abc123
  [ "$status" -eq 2 ]
  run "$MAKE" 0.2.0
  [ "$status" -eq 2 ]
}

@test "installed the way the formula does it, setup writes paths that survive an upgrade" {
  # The formula's install step, done by hand in a fake Homebrew prefix.
  P="$BATS_TEST_TMPDIR/brew"
  keg="$P/Cellar/termainder/0.2.0"
  mkdir -p "$keg/libexec/assets" "$P/bin" "$P/opt"
  cp -R "$ROOT/bin" "$ROOT/lib" "$ROOT/plugin" "$ROOT/integrations" "$keg/libexec/"
  cp -R "$ROOT/assets/sounds" "$keg/libexec/assets/"
  ln -s "$keg/libexec/bin/termainder" "$P/bin/termainder"
  ln -s "$keg" "$P/opt/termainder"
  export HOME="$BATS_TEST_TMPDIR/home" TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/none" TERMAINDER_STATE_DIR="$BATS_TEST_TMPDIR/state" TERMAINDER_SOUND_DIR="$BATS_TEST_TMPDIR/sounds"
  mkdir -p "$HOME"
  run "$P/bin/termainder" init zsh
  [ "$status" -eq 0 ]
  [[ "$output" == *"/libexec/plugin/termainder.plugin.zsh"* ]]
  run "$P/bin/termainder" setup --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"$P/opt/termainder/libexec/integrations/claude-code/termainder-hook"* ]]
  [[ "$output" != *"/Cellar/"*"termainder-hook"* ]]
}
