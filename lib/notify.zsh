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

# send_notification <title> <body>   (backend: TERMAINDER_BACKEND, sound: TERMAINDER_SOUND)
send_notification() {
  local title="$1" body="$2" sound="${TERMAINDER_SOUND:-}"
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
