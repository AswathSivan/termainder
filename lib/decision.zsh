# termainder decision engine. Pure: no macOS calls, no output.
# Written to run under both zsh (the plugin) and bash (the tests).

# should_notify <duration_seconds> <exit_status> <command> <focused: 0|1>
# Returns 0 to notify, 1 to skip. Success and failure both notify; the one
# exception is exit 130 (Ctrl-C): you ended it yourself, so you already know.
should_notify() {
  local duration="$1" code="$2" cmd="$3" focused="$4"
  local threshold="${TERMAINDER_THRESHOLD:-10}"
  local ignore="${TERMAINDER_IGNORE-vim less ssh top}"
  [[ "$threshold" =~ ^[0-9]+$ ]] || threshold=10

  [[ "$duration" =~ ^[0-9]+$ ]] || return 1
  (( duration >= threshold )) || return 1
  [[ "$code" == 130 ]] && return 1

  local prog="${cmd%% *}"
  prog="${prog##*/}"
  # Substring match on padded strings: zsh does not word-split $ignore.
  [[ " $ignore " == *" $prog "* ]] && return 1

  [[ "$focused" == 1 && "${TERMAINDER_ALWAYS:-0}" != 1 ]] && return 1
  return 0
}
