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

# backup_make <backups folder> <timestamp> <file>...: copy the files that exist into a new private
# folder named for the timestamp, and print its path. Prints nothing when none of them exist.
# Backups can hold secrets (settings.json), so the folders are 0700 and the copies 0600.
backup_make() {
  local root="$1" stamp="$2" dir f any=0 n=0
  shift 2
  for f in "$@"; do [[ -f "$f" ]] && any=1; done
  (( any )) || return 0
  ( umask 077; mkdir -p "$root" ) && chmod 700 "$root" || return 1
  dir="$root/$stamp"
  while ! mkdir -m 700 "$dir" 2>/dev/null; do
    n=$((n + 1)); (( n < 100 )) || return 1
    dir="$root/$stamp.$n"
  done
  for f in "$@"; do
    [[ -f "$f" ]] || continue
    cp "$f" "$dir/${f##*/}" && chmod 600 "$dir/${f##*/}" || return 1
  done
  printf '%s\n' "$dir"
}

# backup_prune <backups folder> <how many to keep>: remove all but the newest backups. Only folders
# named like a backup (YYYYMMDD-HHMMSS, optionally .N) are ever removed.
backup_prune() {
  local root="$1" keep="$2" name
  [[ "$keep" =~ ^[0-9]+$ ]] || { echo "termainder: backups to keep must be a number" >&2; return 1; }
  [[ -d "$root" ]] || return 0
  find "$root" -mindepth 1 -maxdepth 1 -type d | sed 's|.*/||' | grep -E '^[0-9]{8}-[0-9]{6}(\.[0-9]+)?$' | sort \
    | awk -v keep="$keep" '{ l[NR] = $0 } END { for (i = 1; i <= NR - keep; i++) print l[i] }' \
    | while IFS= read -r name; do [[ -d "$root/$name" ]] && rm -rf "${root:?}/$name"; done
  return 0
}
