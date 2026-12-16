#!/usr/bin/env bats

setup() {
  export TERMAINDER_SOUND_DIR="$BATS_TEST_TMPDIR/sounds"  # never read the real ~/Library/Sounds
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  unset TERMAINDER_FOCUS TERMAINDER_SHOW_COMMAND TERMAINDER_BACKEND TERMAINDER_SOUND TERMAINDER_SOUND_DONE TERMAINDER_SOUND_FAIL TERMAINDER_SOUND_ATTENTION
  # shellcheck source=lib/notify.zsh
  source "$ROOT/lib/notify.zsh"

  # Stubs record their arguments, one per line, then exit 0.
  STUBS="$BATS_TEST_TMPDIR/stubs"
  CALLS="$BATS_TEST_TMPDIR/calls"
  mkdir -p "$STUBS"
  for tool in osascript terminal-notifier; do
    printf '#!/bin/sh\necho %s >> "%s"\nprintf "%%s\\n" "$@" >> "%s"\n' "$tool" "$CALLS" "$CALLS" > "$STUBS/$tool"
    chmod +x "$STUBS/$tool"
  done
  PATH="$STUBS:$PATH"
}

# --- formatting -------------------------------------------------------------

@test "title says finished on success and failed otherwise" {
  [ "$(format_title 0)" = "✅ Finished" ]
  [ "$(format_title 2)" = "❌ Failed" ]
}

@test "body shows the command and duration on success" {
  [ "$(format_body "make build" 32 0)" = "make build · 32s" ]
}

@test "body adds the exit code on failure" {
  [ "$(format_body "make build" 32 2)" = "make build · exit 2 · 32s" ]
}

@test "durations are shown in minutes and hours" {
  [ "$(format_body c 125 0)" = "c · 2m 5s" ]
  [ "$(format_body c 3725 0)" = "c · 1h 2m" ]
}

@test "newlines in the command become spaces" {
  [ "$(format_body $'a\nb' 10 0)" = "a b · 10s" ]
}

@test "long commands are truncated to 80 characters" {
  long="$(printf 'x%.0s' {1..200})"
  run format_body "$long" 10 0
  [ "$output" = "$(printf 'x%.0s' {1..79})… · 10s" ]
}

@test "truncate_text flattens newlines and caps at 80 characters" {
  [ "$(truncate_text $'a\nb')" = "a b" ]
  [ "$(truncate_text "$(printf 'y%.0s' {1..90})")" = "$(printf 'y%.0s' {1..79})…" ]
}

# --- backends ---------------------------------------------------------------

@test "osascript receives title and body as arguments, never in the script" {
  evil='"; do shell script "touch /tmp/pwned" --'
  send_notification "T" "$evil"
  # Script lines come first; title and body are the last two arguments.
  [ "$(tail -n 2 "$CALLS" | head -n 1)" = "T" ]
  [ "$(tail -n 1 "$CALLS")" = "$evil" ]
  ! grep -q 'pwned' <(head -n -2 "$CALLS")
}

@test "osascript is the default backend" {
  send_notification "T" "B"
  [ "$(head -n 1 "$CALLS")" = "osascript" ]
}

@test "a sound argument is passed as an argument to osascript" {
  send_notification "T" "B" "Glass"
  [ "$(tail -n 1 "$CALLS")" = "Glass" ]
}

@test "terminal-notifier backend passes values as separate arguments" {
  TERMAINDER_BACKEND=terminal-notifier send_notification "T" "-B; rm -rf"
  run cat "$CALLS"
  [ "${lines[0]}" = "terminal-notifier" ]
  [ "${lines[1]}" = "-title" ]
  [ "${lines[2]}" = "T" ]
  [ "${lines[3]}" = "-message" ]
  [ "${lines[4]}" = "-B; rm -rf" ]
}

@test "terminal-notifier gets -sound when a sound is given" {
  TERMAINDER_BACKEND=terminal-notifier send_notification "T" "B" "Glass"
  run cat "$CALLS"
  [ "${lines[5]}" = "-sound" ]
  [ "${lines[6]}" = "Glass" ]
}

@test "an unknown backend fails without calling anything" {
  TERMAINDER_BACKEND=bogus run send_notification "T" "B"
  [ "$status" -ne 0 ]
  [ ! -e "$CALLS" ]
}

@test "no sound argument means no sound" {
  send_notification "T" "B"
  ! grep -q 'sound name' "$CALLS"
}

# sound_for <done|fail|attention>: defaults, overrides, and silence.

@test "sound_for defaults: done Glass, fail Basso, attention Ping" {
  [ "$(sound_for done)" = Glass ]
  [ "$(sound_for fail)" = Basso ]
  [ "$(sound_for attention)" = Ping ]
}

@test "sound_for: a per-event variable wins" {
  TERMAINDER_SOUND_FAIL=Funk run sound_for fail
  [ "$output" = Funk ]
}

@test "sound_for: TERMAINDER_SOUND overrides every default" {
  TERMAINDER_SOUND=Hero run sound_for done
  [ "$output" = Hero ]
  TERMAINDER_SOUND=Hero run sound_for attention
  [ "$output" = Hero ]
}

@test "sound_for: a per-event variable beats TERMAINDER_SOUND" {
  TERMAINDER_SOUND=Hero TERMAINDER_SOUND_DONE=Pop run sound_for done
  [ "$output" = Pop ]
}

@test "sound_for: a variable set to empty means silent" {
  TERMAINDER_SOUND_DONE= run sound_for done
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  TERMAINDER_SOUND= run sound_for fail
  [ -z "$output" ]
}

@test "sound_for: an unknown event fails" {
  run sound_for bogus
  [ "$status" -eq 1 ]
  [ -z "$output" ]
}

@test "sound_for: every per-event variable set to empty means silent" {
  TERMAINDER_SOUND_FAIL= run sound_for fail
  [ "$status" -eq 0 ] && [ -z "$output" ]
  TERMAINDER_SOUND_ATTENTION= run sound_for attention
  [ "$status" -eq 0 ] && [ -z "$output" ]
}

# display_command <command>: what the banner may show. The program name only,
# unless TERMAINDER_SHOW_COMMAND=1. Secrets often live in the arguments.

@test "display_command shows only the program name" {
  [ "$(display_command 'make build --token=abc123')" = make ]
}

@test "display_command strips the directory from the program" {
  [ "$(display_command '/usr/bin/curl -H "Authorization: Bearer x" https://h')" = curl ]
  [ "$(display_command './scripts/deploy.sh prod')" = deploy.sh ]
}

@test "display_command ignores leading whitespace" {
  [ "$(display_command '   ls -la')" = ls ]
}

@test "display_command never shows a leading VAR=value word" {
  out="$(display_command 'API_KEY=hunter2 npm test')"
  [ "$out" = command ]
  out="$(display_command 'FOO="a secret" npm test')"
  [ "$out" = command ]
}

@test "display_command on an empty command shows a placeholder" {
  [ "$(display_command '')" = command ]
  [ "$(display_command '   ')" = command ]
}

@test "display_command shows the full (truncated) command when TERMAINDER_SHOW_COMMAND=1" {
  TERMAINDER_SHOW_COMMAND=1 run display_command 'make build --token=abc123'
  [ "$output" = 'make build --token=abc123' ]
}

@test "display_command full mode still truncates to one short line" {
  long="$(printf 'x%.0s' {1..200})"
  TERMAINDER_SHOW_COMMAND=1 run display_command "$long"
  [ "${#output}" -eq 80 ]
}

@test "display_command does not leak a path-valued assignment" {
  [ "$(display_command 'TOKEN=/secret/path npm test')" = command ]
}

# Our own sounds are used once installed; the system sounds are the fallback.

install_sounds() { mkdir -p "$TERMAINDER_SOUND_DIR"; for n in done fail attention; do : > "$TERMAINDER_SOUND_DIR/termainder-$n.aiff"; done; }

@test "sound_for uses termainder's own sounds when they are installed" {
  install_sounds
  [ "$(sound_for done)" = termainder-done ]
  [ "$(sound_for fail)" = termainder-fail ]
  [ "$(sound_for attention)" = termainder-attention ]
}

@test "sound_for falls back to system sounds for any event whose file is missing" {
  install_sounds
  rm "$TERMAINDER_SOUND_DIR/termainder-fail.aiff"
  [ "$(sound_for done)" = termainder-done ]
  [ "$(sound_for fail)" = Basso ]
}

@test "sound variables still win over installed sounds" {
  install_sounds
  TERMAINDER_SOUND_DONE=Hero run sound_for done
  [ "$output" = Hero ]
  TERMAINDER_SOUND= run sound_for done
  [ -z "$output" ]
}
