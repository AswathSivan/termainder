#!/usr/bin/env bats
# setup: the .zshrc line, and `termainder init zsh`, which that line runs.
# Text in, text out; the real ~/.zshrc is never touched.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  # shellcheck source=lib/setup.zsh
  source "$ROOT/lib/setup.zsh"
  LINE='eval "$(termainder init zsh)"'
}

@test "init zsh prints the line that loads the plugin from where termainder is installed" {
  run "$ROOT/bin/termainder" init zsh
  [ "$status" -eq 0 ]
  [ "$output" = "source \"$ROOT/plugin/termainder.plugin.zsh\"" ]
}

@test "init zsh through a symlink still points at the real plugin" {
  ln -s "$ROOT/bin/termainder" "$BATS_TEST_TMPDIR/termainder"
  run "$BATS_TEST_TMPDIR/termainder" init zsh
  [ "$status" -eq 0 ]
  [ "$output" = "source \"$ROOT/plugin/termainder.plugin.zsh\"" ]
}

@test "init with another shell or nothing is a usage error" {
  run "$ROOT/bin/termainder" init fish
  [ "$status" -eq 2 ]
  run "$ROOT/bin/termainder" init
  [ "$status" -eq 2 ]
}

@test "adding puts a marked line after the existing content" {
  run zshrc_add $'export FOO=bar'
  [ "$status" -eq 0 ]
  [ "$output" = $'export FOO=bar\n\n# termainder\n'"$LINE" ]
}

@test "adding to an empty file gives just the marked line" {
  run zshrc_add ""
  [ "$output" = $'# termainder\n'"$LINE" ]
}

@test "adding twice changes nothing" {
  once="$(zshrc_add $'export FOO=bar')"
  [ "$(zshrc_add "$once")" = "$once" ]
}

@test "an old install.sh source line is replaced by the new line" {
  old=$'export FOO=bar\n\n# termainder\nsource "/Users/me/termainder/plugin/termainder.plugin.zsh"'
  run zshrc_add "$old"
  [ "$output" = $'export FOO=bar\n\n# termainder\n'"$LINE" ]
}

@test "removing takes out the marker and the line, and nothing else" {
  run zshrc_remove $'export FOO=bar\n\n# termainder\n'"$LINE"$'\nexport BAZ=1'
  [ "$output" = $'export FOO=bar\nexport BAZ=1' ]
}

@test "removing also takes out an old install.sh source line" {
  run zshrc_remove $'export FOO=bar\n\n# termainder\nsource "/x/plugin/termainder.plugin.zsh"'
  [ "$output" = 'export FOO=bar' ]
}

@test "adding then removing gives back the original" {
  orig=$'export FOO=bar\n\nalias ll="ls -l"'
  [ "$(zshrc_remove "$(zshrc_add "$orig")")" = "$orig" ]
}

@test "removing from a file without our line changes nothing" {
  [ "$(zshrc_remove $'export FOO=bar')" = 'export FOO=bar' ]
}

@test "a user's own line that merely mentions termainder is left alone" {
  keep='alias tm="termainder status"'
  [ "$(zshrc_remove "$keep")" = "$keep" ]
}
