#!/usr/bin/env bats

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  unset TERMAINDER_BACKEND TERMAINDER_SOUND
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

@test "TERMAINDER_SOUND is passed as an argument to osascript" {
  TERMAINDER_SOUND="Glass" send_notification "T" "B"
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

@test "terminal-notifier gets -sound when TERMAINDER_SOUND is set" {
  TERMAINDER_BACKEND=terminal-notifier TERMAINDER_SOUND=Glass send_notification "T" "B"
  run cat "$CALLS"
  [ "${lines[5]}" = "-sound" ]
  [ "${lines[6]}" = "Glass" ]
}

@test "an unknown backend fails without calling anything" {
  TERMAINDER_BACKEND=bogus run send_notification "T" "B"
  [ "$status" -ne 0 ]
  [ ! -e "$CALLS" ]
}
