#!/usr/bin/env bats
# doctor checks every part of the setup and prints the fix for anything wrong.
# A fake HOME, so the real ~/.zshrc and ~/.claude are only ever read-free.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  TERMAINDER="$ROOT/bin/termainder"
  export HOME="$BATS_TEST_TMPDIR/home"
  unset ZDOTDIR
  export TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/no-config"
  export TERMAINDER_STATE_DIR="$BATS_TEST_TMPDIR/state"
  export TERMAINDER_SOUND_DIR="$BATS_TEST_TMPDIR/sounds"
  mkdir -p "$HOME"
  # The banner is recorded, never shown; the JSON work goes to the real osascript. A termainder
  # link on PATH is the "installed" case.
  STUBS="$BATS_TEST_TMPDIR/stubs"; mkdir -p "$STUBS"
  printf '#!/bin/sh\ncase "$*" in *"display notification"*) exit 0 ;; esac\nexec /usr/bin/osascript "$@"\n' > "$STUBS/osascript"
  chmod +x "$STUBS/osascript"
  # launchctl is recorded, never run: no test may touch the real launchd.
  LCALLS="$BATS_TEST_TMPDIR/launchctl-calls"
  printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s"\n[ -f "%s/lc-fails" ] && exit 1\n[ "$1" = print ] && [ -f "%s/lc-notloaded" ] && exit 1\nexit 0\n' "$LCALLS" "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR" > "$STUBS/launchctl"
  chmod +x "$STUBS/launchctl"
  ln -s "$TERMAINDER" "$STUBS/termainder"
  PATH="$STUBS:/usr/bin:/bin"
  HOOK="$ROOT/integrations/claude-code/termainder-hook"
}

@test "on a Mac where setup was never run, each missing part is named with the fix" {
  run "$TERMAINDER" doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"warning  zsh"*"termainder setup"* ]]
  [[ "$output" == *"Claude Code hooks"*"termainder setup"* ]]
  [[ "$output" == *"sounds"*"termainder setup"* ]]
}

@test "after setup, every part reports ok" {
  "$TERMAINDER" setup --yes > /dev/null
  run "$TERMAINDER" doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok       zsh"* ]]
  [[ "$output" == *"ok       Claude Code hooks"* ]]
  [[ "$output" == *"ok       sounds"* ]]
  [[ "$output" == *"ok       command"* ]]
  [[ "$output" != *"warning  zsh"* ]]
}

@test "an older install.sh source line is called out and the fix named" {
  printf '# termainder\nsource "/old/plugin/termainder.plugin.zsh"\n' > "$HOME/.zshrc"
  run "$TERMAINDER" doctor
  [[ "$output" == *"warning  zsh"*"older"* ]]
  [[ "$output" == *"termainder setup"* ]]
}

@test "hooks that point at a file that is not there are called out" {
  mkdir -p "$HOME/.claude"
  hook="/gone/integrations/claude-code/termainder-hook"
  printf '{"hooks":{"UserPromptSubmit":[{"hooks":[{"type":"command","command":"%s"}]}],"Stop":[{"hooks":[{"type":"command","command":"%s"}]}],"Notification":[{"hooks":[{"type":"command","command":"%s"}]}]}}' "$hook" "$hook" "$hook" > "$HOME/.claude/settings.json"
  run "$TERMAINDER" doctor
  [[ "$output" == *"warning  Claude Code hooks"*"not there"* ]]
  [[ "$output" == *"termainder setup"* ]]
}

@test "only some of the hooks present is called out by event" {
  mkdir -p "$HOME/.claude"
  printf '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"%s"}]}]}}' "$HOOK" > "$HOME/.claude/settings.json"
  run "$TERMAINDER" doctor
  [[ "$output" == *"warning  Claude Code hooks"*"UserPromptSubmit"* ]]
  [[ "$output" == *"Notification"* ]]
}

@test "a settings.json that is not valid JSON is called out, and the fix is by hand" {
  mkdir -p "$HOME/.claude"
  echo '{"hooks": ' > "$HOME/.claude/settings.json"
  run "$TERMAINDER" doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"warning  Claude Code hooks"*"not valid JSON"* ]]
}

@test "a termainder that is not on PATH is called out" {
  rm "$STUBS/termainder"
  run "$TERMAINDER" doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"warning  command"*"not on your PATH"* ]]
}

@test "partly installed sounds are called out" {
  mkdir -p "$TERMAINDER_SOUND_DIR"
  cp "$ROOT/assets/sounds/termainder-done.aiff" "$TERMAINDER_SOUND_DIR/"
  run "$TERMAINDER" doctor
  [[ "$output" == *"warning  sounds"*"termainder setup"* ]]
}

@test "watch at login that was never turned on is a quiet dash with the option named" {
  run "$TERMAINDER" doctor
  [[ "$output" == *"-        watch"*"setup --watch"* ]]
}

@test "watch at login that is installed and running reports ok" {
  "$TERMAINDER" setup --watch --yes > /dev/null
  run "$TERMAINDER" doctor
  [[ "$output" == *"ok       watch"* ]]
}

@test "a LaunchAgent that is installed but not loaded is called out" {
  "$TERMAINDER" setup --watch --yes > /dev/null
  touch "$BATS_TEST_TMPDIR/lc-notloaded"
  run "$TERMAINDER" doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"warning  watch"*"not running"*"setup --watch"* ]]
}

@test "a LaunchAgent whose program is gone is called out" {
  mkdir -p "$HOME/Library/LaunchAgents"
  # shellcheck source=lib/setup.zsh
  source "$ROOT/lib/setup.zsh"
  watch_plist /gone/bin/termainder /tmp/w.log > "$HOME/Library/LaunchAgents/com.termainder.watch.plist"
  run "$TERMAINDER" doctor
  [[ "$output" == *"warning  watch"*"not there"* ]]
}
