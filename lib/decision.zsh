# termainder decision engine. Pure: no macOS calls, no output.
# Written to run under both zsh (the plugin) and bash (the tests).

# should_notify <duration_seconds> <exit_status> <command> <focused: 0|1>
# Returns 0 to notify, 1 to skip. The exit status does not affect the
# decision; both success and failure notify. The notify backend uses it.
should_notify() {
  local duration="$1" cmd="$3" focused="$4"
  local threshold="${TERMAINDER_THRESHOLD:-10}"
  local ignore="${TERMAINDER_IGNORE-vim less ssh top}"
  [[ "$threshold" =~ ^[0-9]+$ ]] || threshold=10

  [[ "$duration" =~ ^[0-9]+$ ]] || return 1
  (( duration >= threshold )) || return 1

  local prog="${cmd%% *}"
  prog="${prog##*/}"
  # Substring match on padded strings: zsh does not word-split $ignore.
  [[ " $ignore " == *" $prog "* ]] && return 1

  [[ "$focused" == 1 && "${TERMAINDER_ALWAYS:-0}" != 1 ]] && return 1
  return 0
}
