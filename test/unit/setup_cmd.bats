#!/usr/bin/env bats
# termainder setup: the command that ties the pieces together. Everything runs in a fake HOME,
# so the real ~/.zshrc and ~/.claude are never touched.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  TERMAINDER="$ROOT/bin/termainder"
  export HOME="$BATS_TEST_TMPDIR/home"
  unset ZDOTDIR
  export TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/no-config"
  export TERMAINDER_STATE_DIR="$BATS_TEST_TMPDIR/state"
  export TERMAINDER_SOUND_DIR="$BATS_TEST_TMPDIR/sounds"
  mkdir -p "$HOME/.claude"
  echo 'export FOO=bar' > "$HOME/.zshrc"
  echo '{"model":"opus"}' > "$HOME/.claude/settings.json"
  # A banner is recorded, never shown; the JSON work (osascript -l JavaScript) goes to the real one.
  STUBS="$BATS_TEST_TMPDIR/stubs"; CALLS="$BATS_TEST_TMPDIR/banners"
  mkdir -p "$STUBS"
  cat > "$STUBS/osascript" <<STUB
#!/bin/sh
case "\$*" in
  *"display notification"*) printf '%s\n' "\$@" >> "$CALLS"; [ -f "$BATS_TEST_TMPDIR/banner-fails" ] && { echo "not allowed" >&2; exit 1; }; exit 0 ;;
esac
exec /usr/bin/osascript "\$@"
STUB
  chmod +x "$STUBS/osascript"
  # launchctl is recorded, never run: no test may touch the real launchd.
  LCALLS="$BATS_TEST_TMPDIR/launchctl-calls"
  printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s"\n[ -f "%s/lc-fails" ] && exit 1\n[ "$1" = print ] && [ -f "%s/lc-notloaded" ] && exit 1\nexit 0\n' "$LCALLS" "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR" > "$STUBS/launchctl"
  chmod +x "$STUBS/launchctl"
  PATH="$STUBS:$PATH"
  HOOK="$ROOT/integrations/claude-code/termainder-hook"
  LINE='eval "$(termainder init zsh)"'
}

# json_get <json> <js expression on x>
json_get() {
  osascript -l JavaScript -e 'function run(a){var x=JSON.parse(a[0]); return String(new Function("x", "return " + a[1])(x))}' -- "$1" "$2"
}

@test "a Homebrew install is referred to by its stable opt path, so an upgrade does not break it" {
  # shellcheck source=lib/setup.zsh
  source "$ROOT/lib/setup.zsh"
  [ "$(stable_root /opt/homebrew/Cellar/termainder/0.3.0)" = /opt/homebrew/opt/termainder ]
  [ "$(stable_root /usr/local/Cellar/termainder/0.3.0)" = /usr/local/opt/termainder ]
  [ "$(stable_root /Users/me/code/termainder)" = /Users/me/code/termainder ]
}

@test "a Homebrew install that keeps its files in libexec keeps that folder in the stable path" {
  # shellcheck source=lib/setup.zsh
  source "$ROOT/lib/setup.zsh"
  [ "$(stable_root /opt/homebrew/Cellar/termainder/0.3.0/libexec)" = /opt/homebrew/opt/termainder/libexec ]
  [ "$(stable_root /usr/local/Cellar/termainder/1.2.3/libexec)" = /usr/local/opt/termainder/libexec ]
}

@test "--dry-run shows what would change and changes nothing" {
  run "$TERMAINDER" setup --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *'eval "$(termainder init zsh)"'* ]]
  [[ "$output" == *"termainder-hook"* ]]
  [[ "$output" == *"Nothing was changed"* ]]
  [ "$(cat "$HOME/.zshrc")" = 'export FOO=bar' ]
  [ "$(cat "$HOME/.claude/settings.json")" = '{"model":"opus"}' ]
  [ ! -e "$TERMAINDER_STATE_DIR/backups" ]
  [ ! -e "$TERMAINDER_SOUND_DIR" ]
}

@test "--yes sets everything up and backs up the originals first" {
  run "$TERMAINDER" setup --yes
  [ "$status" -eq 0 ]
  grep -qxF "$LINE" "$HOME/.zshrc"
  grep -qx 'export FOO=bar' "$HOME/.zshrc"
  s="$(cat "$HOME/.claude/settings.json")"
  [ "$(json_get "$s" "x.model")" = opus ]
  for ev in UserPromptSubmit Stop Notification; do
    [ "$(json_get "$s" "x.hooks.$ev[0].hooks[0].command")" = "$HOOK" ]
  done
  b="$(find "$TERMAINDER_STATE_DIR/backups" -mindepth 1 -maxdepth 1 -type d)"
  [ "$(cat "$b/.zshrc")" = 'export FOO=bar' ]
  [ "$(cat "$b/settings.json")" = '{"model":"opus"}' ]
  [ -f "$TERMAINDER_SOUND_DIR/termainder-done.aiff" ]
  [ -f "$TERMAINDER_SOUND_DIR/termainder-fail.aiff" ]
  [ -f "$TERMAINDER_SOUND_DIR/termainder-attention.aiff" ]
}

@test "running it again says it is already set up and makes no new backup" {
  "$TERMAINDER" setup --yes > /dev/null
  run "$TERMAINDER" setup --yes
  [ "$status" -eq 0 ]
  [[ "$output" == *"already set up"* ]]
  [ "$(find "$TERMAINDER_STATE_DIR/backups" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')" = 1 ]
}

@test "with nobody to ask and no --yes, it refuses and changes nothing" {
  run "$TERMAINDER" setup < /dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"nobody to ask"* ]]
  [ "$(cat "$HOME/.zshrc")" = 'export FOO=bar' ]
}

@test "asked at a terminal, n leaves everything alone and y applies it" {
  command -v script > /dev/null || skip "script is not available"
  run bash -c "(printf 'n\n'; sleep 2) | script -q /dev/null '$TERMAINDER' setup"
  [[ "$output" == *"Nothing was changed"* ]]
  [ "$(cat "$HOME/.zshrc")" = 'export FOO=bar' ]
  run bash -c "(printf 'y\n'; sleep 2) | script -q /dev/null '$TERMAINDER' setup"
  grep -qxF "$LINE" "$HOME/.zshrc"
}

@test "a settings.json that is not valid JSON stops everything before any change" {
  echo '{"hooks": ' > "$HOME/.claude/settings.json"
  run "$TERMAINDER" setup --yes
  [ "$status" -eq 1 ]
  [[ "$output" == *"settings.json"* ]]
  [ "$(cat "$HOME/.zshrc")" = 'export FOO=bar' ]
  [ "$(cat "$HOME/.claude/settings.json")" = '{"hooks": ' ]
  [ ! -e "$TERMAINDER_STATE_DIR/backups" ]
  [ ! -e "$TERMAINDER_SOUND_DIR" ]
}

@test "files that do not exist yet are created" {
  rm -rf "$HOME/.zshrc" "$HOME/.claude"
  run "$TERMAINDER" setup --yes
  [ "$status" -eq 0 ]
  grep -qxF "$LINE" "$HOME/.zshrc"
  [ "$(json_get "$(cat "$HOME/.claude/settings.json")" "x.hooks.Stop[0].hooks[0].command")" = "$HOOK" ]
}

@test "a symlinked .zshrc stays a symlink and its target is updated" {
  mkdir -p "$HOME/dotfiles"
  mv "$HOME/.zshrc" "$HOME/dotfiles/zshrc"
  ln -s "$HOME/dotfiles/zshrc" "$HOME/.zshrc"
  run "$TERMAINDER" setup --yes
  [ "$status" -eq 0 ]
  [ -L "$HOME/.zshrc" ]
  grep -qxF "$LINE" "$HOME/dotfiles/zshrc"
}

@test "the source line an older install.sh wrote is replaced" {
  printf 'export FOO=bar\n\n# termainder\nsource "/old/plugin/termainder.plugin.zsh"\n' > "$HOME/.zshrc"
  run "$TERMAINDER" setup --yes
  [ "$status" -eq 0 ]
  ! grep -q 'termainder.plugin.zsh' "$HOME/.zshrc"
  [ "$(grep -cxF "$LINE" "$HOME/.zshrc")" = 1 ]
}

@test "only the last 5 backups are kept" {
  for d in 20260101-000000 20260102-000000 20260103-000000 20260104-000000 20260105-000000; do
    mkdir -p "$TERMAINDER_STATE_DIR/backups/$d"
  done
  run "$TERMAINDER" setup --yes
  [ "$status" -eq 0 ]
  [ "$(find "$TERMAINDER_STATE_DIR/backups" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')" = 5 ]
  [ ! -e "$TERMAINDER_STATE_DIR/backups/20260101-000000" ]
}

@test "an unknown option is a usage error" {
  run "$TERMAINDER" setup --nope
  [ "$status" -eq 2 ]
}

@test "already set up is recognised even when the file is formatted differently, and it is not rewritten" {
  "$TERMAINDER" setup --yes > /dev/null
  osascript -l JavaScript -e 'function run(a){var t=$.NSString.stringWithContentsOfFileEncodingError(a[0],4,null).js; $(JSON.stringify(JSON.parse(t))).writeToFileAtomicallyEncodingError(a[0],true,4,null); return ""}' -- "$HOME/.claude/settings.json"
  before="$(cat "$HOME/.claude/settings.json")"
  [[ "$before" != *$'\n'* ]]
  run "$TERMAINDER" setup --yes
  [[ "$output" == *"already set up"* ]]
  [ "$(cat "$HOME/.claude/settings.json")" = "$before" ]
}

@test "after applying, one test banner is sent with our own done sound" {
  run "$TERMAINDER" setup --yes
  [ "$status" -eq 0 ]
  grep -qx '✅ termainder' "$CALLS"
  grep -qx 'termainder-done' "$CALLS"
  [[ "$output" == *"test banner"* ]]
  [[ "$output" == *"Script Editor"* ]]
}

@test "no banner for a dry run, a declined change, or when it is already set up" {
  "$TERMAINDER" setup --dry-run > /dev/null
  [ ! -e "$CALLS" ]
  "$TERMAINDER" setup < /dev/null > /dev/null || true
  [ ! -e "$CALLS" ]
  "$TERMAINDER" setup --yes > /dev/null
  rm "$CALLS"
  "$TERMAINDER" setup --yes > /dev/null
  [ ! -e "$CALLS" ]
}

@test "if macOS blocks the banner, setup still succeeds and says what to check" {
  touch "$BATS_TEST_TMPDIR/banner-fails"
  run "$TERMAINDER" setup --yes
  [ "$status" -eq 0 ]
  grep -qxF "$LINE" "$HOME/.zshrc"
  [[ "$output" == *"could not send the test banner"* ]]
  [[ "$output" == *"System Settings"* ]]
  [[ "$output" == *"Script Editor"* ]]
  [[ "$output" == *"termainder test"* ]]
}

@test "undo puts back what setup changed and leaves the rest of your files alone" {
  "$TERMAINDER" setup --yes > /dev/null
  echo "other" > "$TERMAINDER_SOUND_DIR/mine.aiff"
  run "$TERMAINDER" setup --undo --yes
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/.zshrc")" = 'export FOO=bar' ]
  s="$(cat "$HOME/.claude/settings.json")"
  [ "$(json_get "$s" "x.model")" = opus ]
  [ "$(json_get "$s" "x.hooks === undefined")" = true ]
  [ ! -e "$TERMAINDER_SOUND_DIR/termainder-done.aiff" ]
  [ ! -e "$TERMAINDER_SOUND_DIR/termainder-fail.aiff" ]
  [ ! -e "$TERMAINDER_SOUND_DIR/termainder-attention.aiff" ]
  [ -e "$TERMAINDER_SOUND_DIR/mine.aiff" ]
}

@test "undo leaves the hooks of other tools in place" {
  echo '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"/usr/local/bin/other"}]}]}}' > "$HOME/.claude/settings.json"
  "$TERMAINDER" setup --yes > /dev/null
  run "$TERMAINDER" setup --undo --yes
  [ "$status" -eq 0 ]
  s="$(cat "$HOME/.claude/settings.json")"
  [ "$(json_get "$s" "x.hooks.Stop.length")" = 1 ]
  [ "$(json_get "$s" "x.hooks.Stop[0].hooks[0].command")" = "/usr/local/bin/other" ]
}

@test "undo --dry-run shows the removal and changes nothing" {
  "$TERMAINDER" setup --yes > /dev/null
  before="$(cat "$HOME/.zshrc")"
  run "$TERMAINDER" setup --undo --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"Nothing was changed"* ]]
  [[ "$output" == *"-eval"* ]]
  [ "$(cat "$HOME/.zshrc")" = "$before" ]
  [ -e "$TERMAINDER_SOUND_DIR/termainder-done.aiff" ]
}

@test "undo when there is nothing to undo says so and makes no backup" {
  run "$TERMAINDER" setup --undo --yes
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing to undo"* ]]
  [ ! -e "$TERMAINDER_STATE_DIR/backups" ]
}

@test "undo backs up the files it changes first" {
  "$TERMAINDER" setup --yes > /dev/null
  "$TERMAINDER" setup --undo --yes > /dev/null
  [ "$(find "$TERMAINDER_STATE_DIR/backups" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')" = 2 ]
  newest="$(find "$TERMAINDER_STATE_DIR/backups" -mindepth 1 -maxdepth 1 -type d | sort | tail -n 1)"
  grep -qxF "$LINE" "$newest/.zshrc"
}

@test "undo with a settings.json that is not valid JSON changes nothing at all" {
  "$TERMAINDER" setup --yes > /dev/null
  echo '{"hooks": ' > "$HOME/.claude/settings.json"
  run "$TERMAINDER" setup --undo --yes
  [ "$status" -eq 1 ]
  grep -qxF "$LINE" "$HOME/.zshrc"
  [ -e "$TERMAINDER_SOUND_DIR/termainder-done.aiff" ]
}

@test "undo with nobody to ask and no --yes refuses" {
  "$TERMAINDER" setup --yes > /dev/null
  run "$TERMAINDER" setup --undo < /dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"nobody to ask"* ]]
  grep -qxF "$LINE" "$HOME/.zshrc"
}

@test "undo sends no banner" {
  "$TERMAINDER" setup --yes > /dev/null
  rm "$CALLS"
  "$TERMAINDER" setup --undo --yes > /dev/null
  [ ! -e "$CALLS" ]
}

@test "it warns when termainder is not on PATH, because the .zshrc line needs it there" {
  run env PATH="$STUBS:/usr/bin:/bin" "$TERMAINDER" setup --dry-run
  [[ "$output" == *"not on your PATH"* ]]
  ln -s "$TERMAINDER" "$STUBS/termainder"
  run env PATH="$STUBS:/usr/bin:/bin" "$TERMAINDER" setup --dry-run
  [[ "$output" != *"not on your PATH"* ]]
}

# --- watch at login (opt-in) ---
PLIST_REL="Library/LaunchAgents/com.termainder.watch.plist"

@test "setup --watch writes a valid LaunchAgent that runs termainder watch, and loads it" {
  run "$TERMAINDER" setup --watch --yes
  [ "$status" -eq 0 ]
  [ -f "$HOME/$PLIST_REL" ]
  plutil -lint "$HOME/$PLIST_REL"
  [ "$(plutil -extract Label raw -o - "$HOME/$PLIST_REL")" = com.termainder.watch ]
  [ "$(plutil -extract ProgramArguments.0 raw -o - "$HOME/$PLIST_REL")" = "$ROOT/bin/termainder" ]
  [ "$(plutil -extract ProgramArguments.1 raw -o - "$HOME/$PLIST_REL")" = watch ]
  [ "$(plutil -extract RunAtLoad raw -o - "$HOME/$PLIST_REL")" = true ]
  grep -qx "bootstrap gui/$(id -u) $HOME/$PLIST_REL" "$LCALLS"
}

@test "the LaunchAgent's log folder exists and is private, or launchd could not start the job" {
  "$TERMAINDER" setup --watch --yes > /dev/null
  log="$(plutil -extract StandardErrorPath raw -o - "$HOME/$PLIST_REL")"
  [ -d "${log%/*}" ]
  [ "$(stat -f %Lp "${log%/*}")" = 700 ]
}

@test "paths with XML characters are escaped, so the plist stays valid" {
  # shellcheck source=lib/setup.zsh
  source "$ROOT/lib/setup.zsh"
  watch_plist '/tmp/a&b <c>/bin/termainder' '/tmp/x&y/watch.log' > "$BATS_TEST_TMPDIR/p.plist"
  plutil -lint "$BATS_TEST_TMPDIR/p.plist"
  [ "$(plutil -extract ProgramArguments.0 raw -o - "$BATS_TEST_TMPDIR/p.plist")" = '/tmp/a&b <c>/bin/termainder' ]
}

@test "plain setup does not start watch, and points at the option" {
  run "$TERMAINDER" setup --yes
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/$PLIST_REL" ]
  [ ! -e "$LCALLS" ]
  [[ "$output" == *"setup --watch"* ]]
}

@test "plain setup leaves an existing LaunchAgent alone" {
  "$TERMAINDER" setup --watch --yes > /dev/null
  before="$(cat "$HOME/$PLIST_REL")"
  rm "$LCALLS"
  run "$TERMAINDER" setup --yes
  [ "$(cat "$HOME/$PLIST_REL")" = "$before" ]
  [ ! -e "$LCALLS" ]
}

@test "running setup --watch again changes nothing and does not reload" {
  "$TERMAINDER" setup --watch --yes > /dev/null
  rm "$LCALLS"
  run "$TERMAINDER" setup --watch --yes
  [[ "$output" == *"already set up"* ]]
  [ ! -e "$LCALLS" ]
}

@test "a LaunchAgent with an old program path is updated and reloaded" {
  mkdir -p "$HOME/Library/LaunchAgents"
  # shellcheck source=lib/setup.zsh
  source "$ROOT/lib/setup.zsh"
  watch_plist /old/place/bin/termainder /tmp/old.log > "$HOME/$PLIST_REL"
  run "$TERMAINDER" setup --watch --yes
  [ "$(plutil -extract ProgramArguments.0 raw -o - "$HOME/$PLIST_REL")" = "$ROOT/bin/termainder" ]
  grep -q "^bootstrap " "$LCALLS"
}

@test "--dry-run with --watch shows the LaunchAgent and writes nothing" {
  run "$TERMAINDER" setup --watch --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"com.termainder.watch"* ]]
  [ ! -e "$HOME/$PLIST_REL" ]
  [ ! -e "$LCALLS" ]
}

@test "if launchctl cannot load it, setup still succeeds and says it starts at next login" {
  touch "$BATS_TEST_TMPDIR/lc-fails"
  run "$TERMAINDER" setup --watch --yes
  [ "$status" -eq 0 ]
  [ -f "$HOME/$PLIST_REL" ]
  [[ "$output" == *"next login"* ]]
}

@test "undo stops and removes the LaunchAgent and leaves other LaunchAgents alone" {
  "$TERMAINDER" setup --watch --yes > /dev/null
  echo keep > "$HOME/Library/LaunchAgents/com.other.thing.plist"
  rm "$LCALLS"
  run "$TERMAINDER" setup --undo --yes
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/$PLIST_REL" ]
  [ -e "$HOME/Library/LaunchAgents/com.other.thing.plist" ]
  grep -qx "bootout gui/$(id -u)/com.termainder.watch" "$LCALLS"
}

@test "undo without a LaunchAgent never calls launchctl" {
  "$TERMAINDER" setup --yes > /dev/null
  "$TERMAINDER" setup --undo --yes > /dev/null
  [ ! -e "$LCALLS" ]
}

@test "--watch together with --undo is a usage error" {
  run "$TERMAINDER" setup --undo --watch
  [ "$status" -eq 2 ]
}
