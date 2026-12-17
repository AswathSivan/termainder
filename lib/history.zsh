# termainder history: a private, bounded file of finished commands.
# Written to run under both zsh and bash. history_record needs scan.zsh (project_of) and
# redact.zsh (redact_command) to be sourced.
#
# Only the row title is stored (the program and up to two plain words, never a flag or a
# value), and it is redacted first. Nothing in the window needs the full command line.
# Record: time, duration, exit code, tty, app, project, title; tab separated, one per line.

history_dir() { echo "${TERMAINDER_STATE_DIR:-$HOME/Library/Application Support/termainder}"; }
history_file() { echo "$(history_dir)/history"; }
history_enabled() { [[ "${TERMAINDER_HISTORY:-1}" != 0 ]]; }

# _history_app: the terminal application, from $TERM_PROGRAM.
_history_app() {
  local a="${TERM_PROGRAM:-}" re='^[A-Za-z0-9._ -]+$'
  case "$a" in
    Apple_Terminal) echo Terminal ;;
    iTerm.app) echo iTerm2 ;;
    vscode) echo "VS Code" ;;
    ghostty) echo Ghostty ;;
    WarpTerminal) echo Warp ;;
    WezTerm) echo WezTerm ;;
    Hyper) echo Hyper ;;
    "") echo - ;;
    *) if [[ "$a" =~ $re ]]; then echo "$a"; else echo other; fi ;;
  esac
}

# _history_trim <file>: past 100 lines, keep the newest 60 (a rewrite in place, kept private).
_history_trim() {
  local file="$1" n tmp
  n="$(wc -l < "$file" 2> /dev/null)"; n="${n//[[:space:]]/}"
  [[ "$n" =~ ^[0-9]+$ ]] && (( n > 100 )) || return 0
  tmp="$(mktemp "${file%/*}/.history.XXXXXX" 2> /dev/null)" || return 0
  if tail -n 60 "$file" > "$tmp" 2> /dev/null && chmod 600 "$tmp" && mv "$tmp" "$file" 2> /dev/null; then :; else rm -f "$tmp"; fi
}

# history_record <libdir> <finished-epoch> <duration> <exit code> <command>
# Never fails the caller: history is a convenience, not a reason to break a prompt.
history_record() {
  local lib="$1" now="$2" duration="$3" code="$4" cmd="$5" title project tty app dir file line
  history_enabled || return 0
  [[ "$now" =~ ^[0-9]+$ && "$duration" =~ ^[0-9]+$ && "$code" =~ ^[0-9]+$ ]] || return 0
  cmd="${cmd//$'\n'/ }"; cmd="${cmd//$'\t'/ }"
  # the scanner's own title rule, so a finished row is named like the running one was
  title="$(printf 'P 1 1 1 1 t S+ 0 0 0 %s\n' "$cmd" | awk -f "$lib/scan.awk" | awk -F'\t' 'NR == 1 { print $6 }')"
  [[ -n "$title" ]] || return 0
  title="$(redact_command "$lib" "$title")"
  project="$(project_of "$PWD")"; project="${project//$'\t'/ }"
  tty="${TTY:-}"; tty="${tty#/dev/}"; tty="${tty:--}"
  app="$(_history_app)"
  dir="$(history_dir)"; file="$dir/history"
  line="$(printf '%s\t%s\t%s\t%s\t%s\t%s\t%s' "$now" "$duration" "$code" "$tty" "$app" "$project" "$title")"
  ( umask 077; mkdir -p "$dir" && chmod 700 "$dir" && printf '%s\n' "$line" >> "$file" && chmod 600 "$file" ) 2> /dev/null || return 0
  _history_trim "$file"
  return 0
}

# history_read <now-epoch>: valid records from the last 24 hours, newest first, at most 50.
history_read() {
  local file; file="$(history_file)"
  [[ -f "$file" ]] || return 0
  awk -F'\t' -v now="$1" '
    NF == 7 && $1 ~ /^[0-9]+$/ && $2 ~ /^[0-9]+$/ && $3 ~ /^[0-9]+$/ && now - $1 <= 86400 && $1 <= now + 60 { rec[++n] = $0 }
    END { for (i = n; i >= 1 && n - i < 50; i--) print rec[i] }
  ' "$file"
}

# history_count: how many valid records the file holds, whatever their age.
history_count() {
  local file; file="$(history_file)"
  [[ -f "$file" ]] || { echo 0; return 0; }
  awk -F'\t' 'NF == 7 && $1 ~ /^[0-9]+$/ && $2 ~ /^[0-9]+$/ && $3 ~ /^[0-9]+$/ { n++ } END { print n + 0 }' "$file"
}

history_clear() { rm -f "$(history_file)"; }
