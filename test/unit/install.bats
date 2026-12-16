#!/usr/bin/env bats

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  INSTALL="$ROOT/install.sh"
  export ZDOTDIR="$BATS_TEST_TMPDIR/home"
  export TERMAINDER_BIN_DIR="$BATS_TEST_TMPDIR/bin"
  export TERMAINDER_SOUND_DIR="$BATS_TEST_TMPDIR/sounds"
  mkdir -p "$ZDOTDIR"
}

@test "install.sh is executable" {
  [ -x "$INSTALL" ]
}

@test "adds a source line for the plugin to .zshrc" {
  run "$INSTALL"
  [ "$status" -eq 0 ]
  grep -qF "source \"$ROOT/plugin/termainder.plugin.zsh\"" "$ZDOTDIR/.zshrc"
}

@test "keeps existing .zshrc content" {
  echo 'export FOO=bar' > "$ZDOTDIR/.zshrc"
  run "$INSTALL"
  [ "$status" -eq 0 ]
  grep -qF 'export FOO=bar' "$ZDOTDIR/.zshrc"
}

@test "is idempotent: a second run adds nothing" {
  "$INSTALL"
  "$INSTALL"
  [ "$(grep -c 'termainder.plugin.zsh' "$ZDOTDIR/.zshrc")" -eq 1 ]
}

@test "prints the Claude Code hook command with the real path" {
  run "$INSTALL"
  [[ "$output" == *"$ROOT/integrations/claude-code/termainder-hook"* ]]
}

@test "a .zshrc with the installed line still loads in zsh" {
  "$INSTALL"
  run zsh -f -c 'source "$1/.zshrc"; whence -w _termainder_precmd' _ "$ZDOTDIR"
  [ "$status" -eq 0 ]
  [[ "$output" == *"function"* ]]
}

@test "puts a working termainder command in the bin dir" {
  run "$INSTALL"
  [ "$status" -eq 0 ]
  run "$TERMAINDER_BIN_DIR/termainder" --version
  [ "$status" -eq 0 ]
  [[ "$output" == termainder\ * ]]
}

@test "a second run keeps the command working" {
  "$INSTALL"
  run "$INSTALL"
  [ "$status" -eq 0 ]
  run "$TERMAINDER_BIN_DIR/termainder" --version
  [ "$status" -eq 0 ]
}

@test "warns when the bin dir is not on PATH" {
  run env PATH="/usr/bin:/bin" "$INSTALL"
  [[ "$output" == *"not on your PATH"* ]]
}

@test "no PATH warning when the bin dir is on PATH" {
  run env PATH="$TERMAINDER_BIN_DIR:/usr/bin:/bin" "$INSTALL"
  [[ "$output" != *"not on your PATH"* ]]
}

@test "--uninstall removes the plugin line and the command, keeps the rest" {
  echo 'export FOO=bar' > "$ZDOTDIR/.zshrc"
  "$INSTALL"
  run "$INSTALL" --uninstall
  [ "$status" -eq 0 ]
  [ -z "$(grep termainder "$ZDOTDIR/.zshrc" || true)" ]
  grep -qF 'export FOO=bar' "$ZDOTDIR/.zshrc"
  [ ! -e "$TERMAINDER_BIN_DIR/termainder" ]
}

@test "--uninstall leaves a termainder file that is not ours" {
  mkdir -p "$TERMAINDER_BIN_DIR"
  echo mine > "$TERMAINDER_BIN_DIR/termainder"
  run "$INSTALL" --uninstall
  [ "$status" -eq 0 ]
  [ "$(cat "$TERMAINDER_BIN_DIR/termainder")" = mine ]
}

@test "--uninstall when nothing is installed succeeds" {
  run "$INSTALL" --uninstall
  [ "$status" -eq 0 ]
}

@test "an unknown option exits 2" {
  run "$INSTALL" --bogus
  [ "$status" -eq 2 ]
}

@test "refuses to overwrite a termainder file that is not ours, and changes nothing" {
  mkdir -p "$TERMAINDER_BIN_DIR"
  echo mine > "$TERMAINDER_BIN_DIR/termainder"
  run "$INSTALL"
  [ "$status" -eq 1 ]
  [[ "$output" == *"already exists"* ]]
  [ "$(cat "$TERMAINDER_BIN_DIR/termainder")" = mine ]
  [ ! -e "$ZDOTDIR/.zshrc" ]
}

@test "refuses to replace a symlink that points somewhere else" {
  mkdir -p "$TERMAINDER_BIN_DIR"
  ln -s /usr/bin/true "$TERMAINDER_BIN_DIR/termainder"
  run "$INSTALL"
  [ "$status" -eq 1 ]
  [ "$(readlink "$TERMAINDER_BIN_DIR/termainder")" = /usr/bin/true ]
}

@test "replaces a link left by a termainder clone in another folder" {
  mkdir -p "$TERMAINDER_BIN_DIR"
  ln -s /old/place/bin/termainder "$TERMAINDER_BIN_DIR/termainder"
  run "$INSTALL"
  [ "$status" -eq 0 ]
  [ "$(readlink "$TERMAINDER_BIN_DIR/termainder")" = "$ROOT/bin/termainder" ]
}

@test "installs the three sounds" {
  run "$INSTALL"
  [ "$status" -eq 0 ]
  for e in done fail attention; do
    cmp "$ROOT/assets/sounds/termainder-$e.aiff" "$TERMAINDER_SOUND_DIR/termainder-$e.aiff"
  done
}

@test "installing sounds leaves other sounds alone" {
  mkdir -p "$TERMAINDER_SOUND_DIR"
  echo mine > "$TERMAINDER_SOUND_DIR/Mine.aiff"
  "$INSTALL"
  [ "$(cat "$TERMAINDER_SOUND_DIR/Mine.aiff")" = mine ]
}

@test "--uninstall removes our sounds and keeps other sounds" {
  mkdir -p "$TERMAINDER_SOUND_DIR"
  echo mine > "$TERMAINDER_SOUND_DIR/Mine.aiff"
  "$INSTALL"
  run "$INSTALL" --uninstall
  [ "$status" -eq 0 ]
  for e in done fail attention; do [ ! -e "$TERMAINDER_SOUND_DIR/termainder-$e.aiff" ]; done
  [ "$(cat "$TERMAINDER_SOUND_DIR/Mine.aiff")" = mine ]
}
