# termainder setup: the parts that change your files. Written to run under both zsh and bash.

# hooks_merge <settings.json text> <hook path>: the text with termainder's three Claude Code
# hooks added (or updated in place). Prints nothing and fails if the text cannot be used safely.
hooks_merge() {
  osascript -l JavaScript "${TERMAINDER_LIB:-${BASH_SOURCE[0]%/*}}/setup_hooks.js" merge "$1" "$2"
}

# hooks_unmerge <settings.json text>: the text with termainder's hooks removed and nothing else touched.
hooks_unmerge() {
  osascript -l JavaScript "${TERMAINDER_LIB:-${BASH_SOURCE[0]%/*}}/setup_hooks.js" unmerge "$1"
}

# The line setup puts in .zshrc. It runs `termainder init zsh` each time a shell starts, so it keeps
# working after the install folder changes (a Homebrew upgrade moves it).
# shellcheck disable=SC2016  # the $(...) must reach .zshrc unexpanded
_ZSHRC_LINE='eval "$(termainder init zsh)"'

# zshrc_remove <.zshrc text>: the text without our marker comment, our line, the source line an
# older install.sh wrote, and the blank line setup put in front of the marker.
zshrc_remove() {
  printf '%s\n' "$1" | awk -v line="$_ZSHRC_LINE" '
    function ours(s) { return s == "# termainder" || s == line || s ~ /^source ".*\/plugin\/termainder\.plugin\.zsh"$/ }
    { buf[NR] = $0 }
    END {
      for (i = 1; i <= NR; i++) {
        if (ours(buf[i])) continue
        if (buf[i] == "" && i < NR && buf[i + 1] == "# termainder") continue
        out[++n] = buf[i]
      }
      for (i = 1; i <= n; i++) print out[i]
    }'
}

# zshrc_add <.zshrc text>: the text with our marked line at the end, once. An older install.sh
# source line is replaced.
zshrc_add() {
  local base; base="$(zshrc_remove "$1")"
  if [[ -n "$base" ]]; then printf '%s\n\n# termainder\n%s\n' "$base" "$_ZSHRC_LINE"; else printf '# termainder\n%s\n' "$_ZSHRC_LINE"; fi
}
