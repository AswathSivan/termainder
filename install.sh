#!/usr/bin/env bash
# Install termainder from a clone: put the `termainder` command on PATH, then run
# `termainder setup`, which does the rest (zsh line, Claude Code hooks, sounds) with a preview
# and backups. Safe to run more than once.
# Usage: install.sh [--yes]      (--yes confirms setup's question in advance)
#        install.sh --uninstall  (runs `termainder setup --undo --yes`, then removes the command)
set -euo pipefail

root="$(cd "$(dirname "$0")" && pwd)"
bin_dir="${TERMAINDER_BIN_DIR:-$HOME/.local/bin}"
link="$bin_dir/termainder"
yes=""

case "${1:-}" in
  "") ;;
  --yes) yes=--yes ;;
  --uninstall)
    "$root/bin/termainder" setup --undo --yes
    # Only remove the command if it is our link.
    if [[ -L "$link" && "$(readlink "$link")" == "$root/bin/termainder" ]]; then
      rm "$link"
    fi
    exit 0
    ;;
  *) echo "usage: install.sh [--yes | --uninstall]" >&2; exit 2 ;;
esac

# Refuse before changing anything: the command name may belong to someone else.
if { [[ -e "$link" ]] || [[ -L "$link" ]]; } && ! { [[ -L "$link" ]] && [[ "$(readlink "$link")" == */bin/termainder ]]; }; then
  echo "termainder: $link already exists and is not a termainder link. Move it away and run install.sh again." >&2
  exit 1
fi

mkdir -p "$bin_dir"
ln -sf "$root/bin/termainder" "$link"
echo "termainder: command installed at $link"
case ":$PATH:" in
  *":$bin_dir:"*) ;;
  *) echo "termainder: $bin_dir is not on your PATH; add it to ~/.zshrc: export PATH=\"$bin_dir:\$PATH\"" ;;
esac

# shellcheck disable=SC2086  # $yes is empty or one flag
exec "$root/bin/termainder" setup $yes
