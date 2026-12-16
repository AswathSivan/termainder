# termainder focus detection: is the user looking at this shell's terminal?
# App level works for any terminal; Terminal.app and iTerm2 also get a
# tab-level check by comparing ttys. Runs under both zsh and bash.

# Frontmost apps we treat as a terminal (app-level check).
_TERMAINDER_TERMINALS=" com.apple.Terminal com.googlecode.iterm2 com.mitchellh.ghostty dev.warp.Warp-Stable net.kovidgoyal.kitty org.alacritty com.github.wez.wezterm co.zeit.hyper com.microsoft.VSCode com.microsoft.VSCodeInsiders com.todesktop.230313mzl4w4u92 dev.zed.Zed "

_frontmost_bundle_id() {
  local asn line
  asn="$(lsappinfo front 2>/dev/null)" || return 1
  line="$(lsappinfo info -only bundleid "$asn" 2>/dev/null)" || return 1
  line="${line#*=\"}"
  [[ -n "$line" ]] && echo "${line%\"*}"
}

# Prints the tty of the tab the user is looking at, or fails.
_selected_tty() {
  case "$1" in
    com.apple.Terminal)
      osascript -e 'tell application "Terminal" to tty of selected tab of front window' 2>/dev/null ;;
    com.googlecode.iterm2)
      osascript -e 'tell application "iTerm2" to tty of current session of current window' 2>/dev/null ;;
    *) return 1 ;;
  esac
}

# process_tty <pid>: prints the terminal device of the nearest ancestor of <pid>
# (or <pid> itself) that has one, or fails. Hooks and the CLI run without a
# terminal of their own, so they look for the one they were started from.
process_tty() {
  local pid="$1" tty ppid depth=0
  while (( depth++ < 6 )); do
    tty="$(ps -o tty= -p "$pid" 2>/dev/null | tr -d ' ')"
    if [[ -n "$tty" && "$tty" != "??" ]]; then
      echo "/dev/$tty"
      return 0
    fi
    ppid="$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')"
    [[ "$ppid" =~ ^[0-9]+$ ]] && (( ppid > 1 )) || return 1
    pid="$ppid"
  done
  return 1
}

# focus_flag <shell_tty>: prints 1 if you are looking at this shell's terminal,
# 0 if not. Pass it as the `focused` argument of should_notify.
#
# A notification is only hidden when we can prove this shell is the tab or pane
# in front: Terminal.app and iTerm2 report that. Any other terminal, or a failed
# query, gives 0, so you are never left without a notification because another
# window of the same app was in front. TERMAINDER_FOCUS=app opts into the
# coarser rule: quiet whenever the terminal app is in front.
focus_flag() {
  local tty="$1" bundle selected
  bundle="$(_frontmost_bundle_id)" || { echo 0; return; }
  [[ "$_TERMAINDER_TERMINALS" == *" $bundle "* ]] || { echo 0; return; }
  if [[ "${TERMAINDER_FOCUS:-}" == app ]]; then
    echo 1
  elif [[ -n "$tty" ]] && selected="$(_selected_tty "$bundle")" && [[ -n "$selected" ]]; then
    [[ "$selected" == "$tty" ]] && echo 1 || echo 0
  else
    echo 0
  fi
}
