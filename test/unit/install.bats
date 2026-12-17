#!/usr/bin/env bats

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  INSTALL="$ROOT/install.sh"
  export HOME="$BATS_TEST_TMPDIR/home"
  export ZDOTDIR="$HOME"
  export TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/no-config"
  export TERMAINDER_STATE_DIR="$BATS_TEST_TMPDIR/state"
  export TERMAINDER_BIN_DIR="$BATS_TEST_TMPDIR/bin"
  export TERMAINDER_SOUND_DIR="$BATS_TEST_TMPDIR/sounds"
  mkdir -p "$ZDOTDIR"
  # A banner is recorded, never shown; the JSON work (osascript -l JavaScript) goes to the real one.
  STUBS="$BATS_TEST_TMPDIR/stubs"; mkdir -p "$STUBS"
  printf '#!/bin/sh\ncase "$*" in *"display notification"*) exit 0 ;; esac\nexec /usr/bin/osascript "$@"\n' > "$STUBS/osascript"
  chmod +x "$STUBS/osascript"
  # launchctl is recorded, never run: no test may touch the real launchd.
  LCALLS="$BATS_TEST_TMPDIR/launchctl-calls"
  printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s"\n[ -f "%s/lc-fails" ] && exit 1\n[ "$1" = print ] && [ -f "%s/lc-notloaded" ] && exit 1\nexit 0\n' "$LCALLS" "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR" > "$STUBS/launchctl"
  chmod +x "$STUBS/launchctl"
  PATH="$STUBS:$PATH"
}

@test "install.sh is executable" {
  [ -x "$INSTALL" ]
}

@test "adds a source line for the plugin to .zshrc" {
  run "$INSTALL" --yes
  [ "$status" -eq 0 ]
  grep -qxF 'eval "$(termainder init zsh)"' "$ZDOTDIR/.zshrc"
}

@test "keeps existing .zshrc content" {
  echo 'export FOO=bar' > "$ZDOTDIR/.zshrc"
  run "$INSTALL" --yes
  [ "$status" -eq 0 ]
  grep -qF 'export FOO=bar' "$ZDOTDIR/.zshrc"
}

@test "is idempotent: a second run adds nothing" {
  "$INSTALL" --yes
  "$INSTALL" --yes
  [ "$(grep -c 'termainder init zsh' "$ZDOTDIR/.zshrc")" -eq 1 ]
}

@test "wires the Claude Code hooks into settings.json with the real path" {
  run "$INSTALL" --yes
  [ "$status" -eq 0 ]
  grep -qF "$ROOT/integrations/claude-code/termainder-hook" "$HOME/.claude/settings.json"
}

@test "a .zshrc with the installed line still loads in zsh" {
  "$INSTALL" --yes
  run env PATH="$TERMAINDER_BIN_DIR:$PATH" zsh -f -c 'source "$1/.zshrc"; whence -w _termainder_precmd' _ "$ZDOTDIR"
  [ "$status" -eq 0 ]
  [[ "$output" == *"function"* ]]
}

@test "puts a working termainder command in the bin dir" {
  run "$INSTALL" --yes
  [ "$status" -eq 0 ]
  run "$TERMAINDER_BIN_DIR/termainder" --version
  [ "$status" -eq 0 ]
  [[ "$output" == termainder\ * ]]
}

@test "a second run keeps the command working" {
  "$INSTALL" --yes
  run "$INSTALL" --yes
  [ "$status" -eq 0 ]
  run "$TERMAINDER_BIN_DIR/termainder" --version
  [ "$status" -eq 0 ]
}

@test "warns when the bin dir is not on PATH" {
  run env PATH="$STUBS:/usr/bin:/bin" "$INSTALL" --yes
  [[ "$output" == *"not on your PATH"* ]]
}

@test "no PATH warning when the bin dir is on PATH" {
  run env PATH="$TERMAINDER_BIN_DIR:$STUBS:/usr/bin:/bin" "$INSTALL" --yes
  [[ "$output" != *"not on your PATH"* ]]
}

@test "--uninstall removes the plugin line, the hooks and the command, keeps the rest" {
  echo 'export FOO=bar' > "$ZDOTDIR/.zshrc"
  "$INSTALL" --yes
  run "$INSTALL" --uninstall
  [ "$status" -eq 0 ]
  [ -z "$(grep termainder "$ZDOTDIR/.zshrc" || true)" ]
  grep -qF 'export FOO=bar' "$ZDOTDIR/.zshrc"
  [ ! -e "$TERMAINDER_BIN_DIR/termainder" ]
  ! grep -q termainder "$HOME/.claude/settings.json"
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
  run "$INSTALL" --yes
  [ "$status" -eq 1 ]
  [[ "$output" == *"already exists"* ]]
  [ "$(cat "$TERMAINDER_BIN_DIR/termainder")" = mine ]
  [ ! -e "$ZDOTDIR/.zshrc" ]
}

@test "refuses to replace a symlink that points somewhere else" {
  mkdir -p "$TERMAINDER_BIN_DIR"
  ln -s /usr/bin/true "$TERMAINDER_BIN_DIR/termainder"
  run "$INSTALL" --yes
  [ "$status" -eq 1 ]
  [ "$(readlink "$TERMAINDER_BIN_DIR/termainder")" = /usr/bin/true ]
}

@test "replaces a link left by a termainder clone in another folder" {
  mkdir -p "$TERMAINDER_BIN_DIR"
  ln -s /old/place/bin/termainder "$TERMAINDER_BIN_DIR/termainder"
  run "$INSTALL" --yes
  [ "$status" -eq 0 ]
  [ "$(readlink "$TERMAINDER_BIN_DIR/termainder")" = "$ROOT/bin/termainder" ]
}

@test "installs the three sounds" {
  run "$INSTALL" --yes
  [ "$status" -eq 0 ]
  for e in done fail attention; do
    cmp "$ROOT/assets/sounds/termainder-$e.aiff" "$TERMAINDER_SOUND_DIR/termainder-$e.aiff"
  done
}

@test "installing sounds leaves other sounds alone" {
  mkdir -p "$TERMAINDER_SOUND_DIR"
  echo mine > "$TERMAINDER_SOUND_DIR/Mine.aiff"
  "$INSTALL" --yes
  [ "$(cat "$TERMAINDER_SOUND_DIR/Mine.aiff")" = mine ]
}

@test "--uninstall removes our sounds and keeps other sounds" {
  mkdir -p "$TERMAINDER_SOUND_DIR"
  echo mine > "$TERMAINDER_SOUND_DIR/Mine.aiff"
  "$INSTALL" --yes
  run "$INSTALL" --uninstall
  [ "$status" -eq 0 ]
  for e in done fail attention; do [ ! -e "$TERMAINDER_SOUND_DIR/termainder-$e.aiff" ]; done
  [ "$(cat "$TERMAINDER_SOUND_DIR/Mine.aiff")" = mine ]
}

@test "install without --yes and with nobody to ask stops at setup's question" {
  run "$INSTALL" < /dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"nobody to ask"* ]]
  [ ! -e "$ZDOTDIR/.zshrc" ]
}

@test "install does not touch the real home: everything lands in the fake one" {
  "$INSTALL" --yes > /dev/null
  [ -f "$HOME/.claude/settings.json" ]
  [ -d "$TERMAINDER_STATE_DIR/backups" ] || [ ! -e "$TERMAINDER_STATE_DIR/backups" ]
}
