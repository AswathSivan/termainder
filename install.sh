#!/usr/bin/env bash
# Install termainder: load the zsh plugin from ~/.zshrc, put `termainder` on
# PATH, and print the Claude Code hook snippet. Safe to run more than once.
# Usage: install.sh [--uninstall]
set -euo pipefail

root="$(cd "$(dirname "$0")" && pwd)"
zshrc="${ZDOTDIR:-$HOME}/.zshrc"
bin_dir="${TERMAINDER_BIN_DIR:-$HOME/.local/bin}"
link="$bin_dir/termainder"
sound_dir="${TERMAINDER_SOUND_DIR:-$HOME/Library/Sounds}"
line="source \"$root/plugin/termainder.plugin.zsh\""

uninstall() {
  if [[ -f "$zshrc" ]]; then
    local kept
    kept="$(grep -vxF -e '# termainder' -e "$line" "$zshrc" || true)"
    # Rewrite in place so a symlinked .zshrc stays a symlink.
    if [[ -n "$kept" ]]; then printf '%s\n' "$kept" > "$zshrc"; else : > "$zshrc"; fi
  fi
  # Only remove the command if it is our link.
  if [[ -L "$link" && "$(readlink "$link")" == "$root/bin/termainder" ]]; then
    rm "$link"
  fi
  # Only our own three files; other sounds in the folder stay.
  rm -f "$sound_dir"/termainder-done.aiff "$sound_dir"/termainder-fail.aiff "$sound_dir"/termainder-attention.aiff
  echo "termainder: uninstalled. Claude Code hooks in ~/.claude/settings.json must be removed by hand."
}

case "${1:-}" in
  "") ;;
  --uninstall) uninstall; exit 0 ;;
  *) echo "usage: install.sh [--uninstall]" >&2; exit 2 ;;
esac

# Refuse before changing anything: the command name may belong to someone else.
if { [[ -e "$link" ]] || [[ -L "$link" ]]; } && ! { [[ -L "$link" ]] && [[ "$(readlink "$link")" == */bin/termainder ]]; }; then
  echo "termainder: $link already exists and is not a termainder link. Move it away and run install.sh again." >&2
  exit 1
fi

if grep -qF "$line" "$zshrc" 2>/dev/null; then
  echo "termainder: already in $zshrc"
else
  printf '\n# termainder\n%s\n' "$line" >> "$zshrc"
  echo "termainder: added to $zshrc (open a new terminal to load it)"
fi

mkdir -p "$bin_dir"
ln -sf "$root/bin/termainder" "$link"
echo "termainder: command installed at $link"

mkdir -p "$sound_dir"
cp "$root"/assets/sounds/termainder-*.aiff "$sound_dir/"
echo "termainder: sounds installed in $sound_dir"
case ":$PATH:" in
  *":$bin_dir:"*) ;;
  *) echo "termainder: $bin_dir is not on your PATH; add it to ~/.zshrc: export PATH=\"$bin_dir:\$PATH\"" ;;
esac

hook="$root/integrations/claude-code/termainder-hook"
cat <<EOF

For Claude Code, add this to ~/.claude/settings.json (merge with any existing hooks):

{
  "hooks": {
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "$hook" }] }],
    "Stop": [{ "hooks": [{ "type": "command", "command": "$hook" }] }],
    "Notification": [{ "hooks": [{ "type": "command", "command": "$hook" }] }]
  }
}

Then run: termainder doctor
EOF
