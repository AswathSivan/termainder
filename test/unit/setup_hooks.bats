#!/usr/bin/env bats
bats_require_minimum_version 1.5.0
# setup: add and remove termainder's Claude Code hooks in a settings.json text.
# Pure text in, text out; the real ~/.claude is never touched.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  # shellcheck source=lib/setup.zsh
  source "$ROOT/lib/setup.zsh"
  HOOK="/opt/homebrew/opt/termainder/integrations/claude-code/termainder-hook"
}

# json_get <json> <js expression on x>: evaluate a JavaScript expression on the parsed JSON.
json_get() {
  osascript -l JavaScript -e 'function run(a){var x=JSON.parse(a[0]); return String(new Function("x", "return " + a[1])(x))}' -- "$1" "$2"
}

@test "an empty or missing settings file gets all three hooks" {
  run hooks_merge "" "$HOOK"
  [ "$status" -eq 0 ]
  for ev in UserPromptSubmit Stop Notification; do
    [ "$(json_get "$output" "x.hooks.$ev[0].hooks[0].command")" = "$HOOK" ]
  done
}

@test "other settings are kept" {
  run hooks_merge '{"model":"opus","theme":"dark"}' "$HOOK"
  [ "$status" -eq 0 ]
  [ "$(json_get "$output" "x.model + x.theme")" = "opusdark" ]
}

@test "hooks that are not ours stay, ours is added next to them" {
  in='{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"/usr/local/bin/other"}]}]}}'
  run hooks_merge "$in" "$HOOK"
  [ "$status" -eq 0 ]
  [ "$(json_get "$output" "x.hooks.Stop.length")" = 2 ]
  [ "$(json_get "$output" "x.hooks.Stop[0].hooks[0].command")" = "/usr/local/bin/other" ]
  [ "$(json_get "$output" "x.hooks.Stop[1].hooks[0].command")" = "$HOOK" ]
}

@test "running it twice changes nothing" {
  once="$(hooks_merge '{"model":"opus"}' "$HOOK")"
  twice="$(hooks_merge "$once" "$HOOK")"
  [ "$once" = "$twice" ]
}

@test "a stale termainder path is replaced, not duplicated" {
  old="/Users/me/old-clone/integrations/claude-code/termainder-hook"
  in="$(hooks_merge '{}' "$old")"
  run hooks_merge "$in" "$HOOK"
  [ "$status" -eq 0 ]
  [ "$(json_get "$output" "x.hooks.Stop.length")" = 1 ]
  [ "$(json_get "$output" "x.hooks.Stop[0].hooks[0].command")" = "$HOOK" ]
}

@test "text that is not JSON is refused and nothing is printed" {
  run --separate-stderr hooks_merge '{"hooks": ' "$HOOK"
  [ "$status" -ne 0 ]
  [ -z "$output" ]
}

@test "a hooks value of the wrong shape is refused" {
  run hooks_merge '{"hooks":[1,2]}' "$HOOK"
  [ "$status" -ne 0 ]
  run hooks_merge '{"hooks":{"Stop":"nope"}}' "$HOOK"
  [ "$status" -ne 0 ]
}

@test "removing takes out only ours and keeps the rest" {
  in='{"model":"opus","hooks":{"Stop":[{"hooks":[{"type":"command","command":"/usr/local/bin/other"}]}]}}'
  merged="$(hooks_merge "$in" "$HOOK")"
  run hooks_unmerge "$merged"
  [ "$status" -eq 0 ]
  [ "$(json_get "$output" "x.hooks.Stop.length")" = 1 ]
  [ "$(json_get "$output" "x.hooks.Stop[0].hooks[0].command")" = "/usr/local/bin/other" ]
  [ "$(json_get "$output" "x.hooks.UserPromptSubmit === undefined")" = true ]
  [ "$(json_get "$output" "x.model")" = opus ]
}

@test "removing from a file that only has ours leaves no empty hooks key" {
  merged="$(hooks_merge '{"model":"opus"}' "$HOOK")"
  run hooks_unmerge "$merged"
  [ "$status" -eq 0 ]
  [ "$(json_get "$output" "x.hooks === undefined")" = true ]
  [ "$(json_get "$output" "x.model")" = opus ]
}

@test "removing from a file without ours changes nothing" {
  in='{"model":"opus"}'
  run hooks_unmerge "$in"
  [ "$status" -eq 0 ]
  [ "$(json_get "$output" "x.model")" = opus ]
}

@test "normalizing only re-indents: the content is the same" {
  run hooks_normalize '{"model":"opus","hooks":{"Stop":[]}}'
  [ "$status" -eq 0 ]
  [ "$output" = $'{\n  "model": "opus",\n  "hooks": {\n    "Stop": []\n  }\n}' ]
}

@test "listing prints each of our hooks as event and command, and ignores other tools' hooks" {
  other='{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"/usr/local/bin/other"}]}]}}'
  run hooks_list "$other"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  merged="$(hooks_merge "$other" "$HOOK")"
  run hooks_list "$merged"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'UserPromptSubmit\t%s\nStop\t%s\nNotification\t%s' "$HOOK" "$HOOK" "$HOOK")" ]
}

@test "listing refuses text that is not JSON" {
  run --separate-stderr hooks_list '{"hooks": '
  [ "$status" -ne 0 ]
}
