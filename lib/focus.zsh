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

# focus_flag <shell_tty>: prints 1 if focused, 0 if away. Pass it as the
# `focused` argument of should_notify.
focus_flag() {
  local tty="$1" bundle selected
  bundle="$(_frontmost_bundle_id)" || { echo 0; return; }
  [[ "$_TERMAINDER_TERMINALS" == *" $bundle "* ]] || { echo 0; return; }
  # Terminal is frontmost. Refine by tab when we can; otherwise trust app level.
  if [[ -n "$tty" ]] && selected="$(_selected_tty "$bundle")" && [[ -n "$selected" ]]; then
    [[ "$selected" == "$tty" ]] && echo 1 || echo 0
  else
    echo 1
  fi
}
