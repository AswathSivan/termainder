# termainder config: settings from a file, with environment variables winning.
# Written to run under both zsh and bash.
#
# The file is read as DATA and never sourced: each line is matched against the
# list of known keys and its value is validated, so nothing in the file can run
# code. A file that other users can write is ignored.

_TERMAINDER_KEYS="TERMAINDER_THRESHOLD TERMAINDER_IGNORE TERMAINDER_ALWAYS TERMAINDER_FOCUS TERMAINDER_SHOW_COMMAND TERMAINDER_SOUND TERMAINDER_SOUND_DONE TERMAINDER_SOUND_FAIL TERMAINDER_SOUND_ATTENTION TERMAINDER_BACKEND TERMAINDER_REMIND_MINUTES TERMAINDER_WORKERS TERMAINDER_AGENTS TERMAINDER_HISTORY"
_TERMAINDER_FROM_FILE=""        # the keys this file set, so a reload can undo exactly those
_TERMAINDER_CONFIG_PROBLEM=""   # why the file was ignored, for `termainder doctor`
_TERMAINDER_CONFIG_MTIME=""

# _cfg_setpath: sets _cfg_f. (A variable, not command substitution, so no process is started.)
_cfg_setpath() { _cfg_f="${TERMAINDER_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/termainder/config}"; }
config_path() { _cfg_setpath; echo "$_cfg_f"; }

# _cfg_isset <name>: is the variable set, even if empty? The name always comes
# from the list above, never from the file.
_cfg_isset() { eval "[ -n \"\${$1+x}\" ]"; }

# _cfg_mtime <file>: sets _cfg_mt to the modification time, or "" if the file is missing.
# zsh uses its built-in zstat, which starts no process.
_cfg_mtime() {
  _cfg_mt=""
  [[ -e "$1" ]] || return 0
  if [[ -n "${ZSH_VERSION-}" ]] && whence -w zstat > /dev/null 2>&1; then
    # shellcheck disable=SC2154  # zstat -A (zsh only) assigns _cfg_st
    zstat -A _cfg_st +mtime -- "$1" 2> /dev/null && _cfg_mt="${_cfg_st[1]}"
  else
    _cfg_mt="$(command stat -L -f %m "$1" 2> /dev/null)"
  fi
}

# _cfg_valid <key> <value>: 0 if the value is acceptable for that key.
_cfg_valid() {
  local key="$1" v="$2" re
  (( ${#v} <= 200 )) || return 1
  case "$key" in
    TERMAINDER_THRESHOLD | TERMAINDER_REMIND_MINUTES) re='^[0-9]{1,5}$' ;;
    TERMAINDER_ALWAYS | TERMAINDER_SHOW_COMMAND | TERMAINDER_HISTORY) re='^[01]$' ;;
    TERMAINDER_FOCUS) re='^(app)?$' ;;
    TERMAINDER_BACKEND) re='^(osascript|terminal-notifier)$' ;;
    TERMAINDER_SOUND | TERMAINDER_SOUND_DONE | TERMAINDER_SOUND_FAIL | TERMAINDER_SOUND_ATTENTION) re='^[A-Za-z0-9._ -]*$' ;;
    *) re='^[A-Za-z0-9._:+ -]*$' ;;   # ignore, workers and agents: plain words
  esac
  [[ "$v" =~ $re ]]
}

# _cfg_parse <line>: sets _cfg_k and _cfg_v, or returns 1 for a line to skip.
_cfg_parse() {
  local line="$1"
  line="${line%$'\r'}"
  (( ${#line} <= 400 )) || return 1
  line="${line#"${line%%[![:space:]]*}"}"
  line="${line%"${line##*[![:space:]]}"}"
  [[ -z "$line" || "$line" == \#* || "$line" != *=* ]] && return 1
  _cfg_k="${line%%=*}"
  _cfg_v="${line#*=}"
  _cfg_k="${_cfg_k%"${_cfg_k##*[![:space:]]}"}"
  _cfg_v="${_cfg_v#"${_cfg_v%%[![:space:]]*}"}"
  if (( ${#_cfg_v} >= 2 )); then
    case "$_cfg_v" in
      \"*\") _cfg_v="${_cfg_v#\"}"; _cfg_v="${_cfg_v%\"}" ;;
      \'*\') _cfg_v="${_cfg_v#\'}"; _cfg_v="${_cfg_v%\'}" ;;
    esac
  fi
  return 0
}

# _cfg_unload: unset exactly the variables the file set. The list holds only
# known key names, and eval splits it into words the same way in zsh and bash.
_cfg_unload() {
  eval "for _cfg_u in $_TERMAINDER_FROM_FILE; do unset \"\$_cfg_u\"; done"
  _TERMAINDER_FROM_FILE=""
}

# config_load: read the config file. A problem is recorded, never returned as a failure.
config_load() {
  local n=0 line perm uid
  _TERMAINDER_CONFIG_PROBLEM=""
  _cfg_setpath
  _cfg_mtime "$_cfg_f"
  _TERMAINDER_CONFIG_MTIME="$_cfg_mt"
  [[ -f "$_cfg_f" ]] || return 0
  read -r perm uid <<< "$(command stat -L -f '%Lp %u' "$_cfg_f" 2> /dev/null)"
  if [[ -z "$perm" ]] || (( 8#$perm & 8#22 )); then
    _TERMAINDER_CONFIG_PROBLEM="$_cfg_f is writable by others. Run: chmod 600 \"$_cfg_f\""
    return 0
  fi
  if [[ "$uid" != "$(id -u)" ]]; then
    _TERMAINDER_CONFIG_PROBLEM="$_cfg_f belongs to another user"
    return 0
  fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    (( ++n > 300 )) && break
    _cfg_parse "$line" || continue
    case " $_TERMAINDER_KEYS " in *" $_cfg_k "*) ;; *) continue ;; esac
    _cfg_valid "$_cfg_k" "$_cfg_v" || continue
    _cfg_isset "$_cfg_k" && continue   # an environment variable always wins
    eval "export $_cfg_k=\"\$_cfg_v\""
    _TERMAINDER_FROM_FILE="$_TERMAINDER_FROM_FILE $_cfg_k"
  done < "$_cfg_f"
  return 0
}

# config_refresh: reload if the file changed since it was last read. Cheap: one stat, no process in zsh.
config_refresh() {
  _cfg_setpath
  _cfg_mtime "$_cfg_f"
  [[ "$_cfg_mt" == "$_TERMAINDER_CONFIG_MTIME" ]] && return 0
  _cfg_unload
  config_load
}
