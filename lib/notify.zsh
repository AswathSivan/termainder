# termainder notifications: message formatting and backends.
# Written to run under both zsh (the plugin) and bash (the tests).
# Untrusted text (the command) is only ever passed as an argument, never
# interpolated into AppleScript or a shell string.

_TERMAINDER_MAX_CMD=80

# format_title <exit_status>
format_title() {
  if [[ "$1" == 0 ]]; then echo "✅ Finished"; else echo "❌ Failed"; fi
}

# truncate_text <text>: one line, at most 80 characters.
truncate_text() {
  local text="${1//$'\n'/ }"
  if (( ${#text} > _TERMAINDER_MAX_CMD )); then
    text="${text:0:_TERMAINDER_MAX_CMD-1}…"
  fi
  echo "$text"
}

# display_command <command>: what a banner may show. Arguments often hold
# secrets, so by default only the program name; TERMAINDER_SHOW_COMMAND=1 shows
# the full command. A leading VAR=value word shows "command": quoted values
# cannot be split safely, so we do not try to find the program after it.
display_command() {
  local cmd="$1" word
  if [[ "${TERMAINDER_SHOW_COMMAND:-0}" == 1 ]]; then
    truncate_text "$cmd"
    return
  fi
  cmd="${cmd#"${cmd%%[![:space:]]*}"}"
  word="${cmd%%[[:space:]]*}"
  if [[ -z "$word" || "$word" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
    echo command
  else
    echo "${word##*/}"
  fi
}

# format_body <command> <duration_seconds> <exit_status>
format_body() {
  local cmd duration="$2" code="$3" elapsed
  cmd="$(truncate_text "$1")"
  if (( duration >= 3600 )); then
    elapsed="$((duration / 3600))h $((duration % 3600 / 60))m"
  elif (( duration >= 60 )); then
    elapsed="$((duration / 60))m $((duration % 60))s"
  else
    elapsed="${duration}s"
  fi
  if [[ "$code" == 0 ]]; then
    echo "$cmd · $elapsed"
  else
    echo "$cmd · exit $code · $elapsed"
  fi
}

# _default_sound <event> <system sound>: our own sound once install.sh has put
# it in the sound folder, otherwise the macOS system sound.
_default_sound() {
  if [[ -f "${TERMAINDER_SOUND_DIR:-$HOME/Library/Sounds}/termainder-$1.aiff" ]]; then
    echo "termainder-$1"
  else
    echo "$2"
  fi
}

# sound_for <done|fail|attention>: prints the sound name for an event.
# Precedence: TERMAINDER_SOUND_<EVENT>, then TERMAINDER_SOUND, then the default.
# A variable that is set but empty means silent.
sound_for() {
  case "$1" in
    done) echo "${TERMAINDER_SOUND_DONE-${TERMAINDER_SOUND-$(_default_sound "done" Glass)}}" ;;
    fail) echo "${TERMAINDER_SOUND_FAIL-${TERMAINDER_SOUND-$(_default_sound fail Basso)}}" ;;
    attention) echo "${TERMAINDER_SOUND_ATTENTION-${TERMAINDER_SOUND-$(_default_sound attention Ping)}}" ;;
    *) return 1 ;;
  esac
}

# send_notification <title> <body> [sound]   (backend: TERMAINDER_BACKEND)
send_notification() {
  local title="$1" body="$2" sound="${3:-}"
  case "${TERMAINDER_BACKEND:-osascript}" in
    osascript)
      # `--` stops osascript from reading a leading-dash argument as an option.
      if [[ -n "$sound" ]]; then
        osascript -e 'on run argv' \
          -e 'display notification (item 2 of argv) with title (item 1 of argv) sound name (item 3 of argv)' \
          -e 'end run' -- "$title" "$body" "$sound"
      else
        osascript -e 'on run argv' \
          -e 'display notification (item 2 of argv) with title (item 1 of argv)' \
          -e 'end run' -- "$title" "$body"
      fi
      ;;
    terminal-notifier)
      if [[ -n "$sound" ]]; then
        terminal-notifier -title "$title" -message "$body" -sound "$sound"
      else
        terminal-notifier -title "$title" -message "$body"
      fi
      ;;
    *)
      echo "termainder: unknown backend '${TERMAINDER_BACKEND}'" >&2
      return 1
      ;;
  esac
}
