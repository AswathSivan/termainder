# termainder stop: end one process termainder shows, safely. Runs under bash 3.2 and zsh. Needs scan.zsh.
#
# The rules, in the order they are checked. Any failure sends no signal at all:
#   1. the pid is a number above 1
#   2. it is not this process, nor the shell or terminal this command runs in (an ancestor)
#   3. it is a row the scanner shows right now, and not an idle shell
#   4. it is yours, and it leads its own process group (the signal goes to the whole group, like Ctrl-C)
#   5. you said yes (a question, or --yes; with nobody to ask, it refuses)
#   6. its start time is the same just before the signal as when it was checked
# It sends Ctrl-C (SIGINT), waits, and reports. It never escalates by itself: --force sends TERM, then KILL.

stop_say() { printf '%s\n' "$*"; }

# _stop_is_ancestor <pid>: is <pid> this process or one of its parents?
_stop_is_ancestor() {
  local p="$$" depth=0
  while [[ "$p" =~ ^[0-9]+$ ]] && (( p > 1 && depth++ < 40 )); do
    [[ "$p" == "$1" ]] && return 0
    p="$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')"
  done
  return 1
}

# _stop_wait <pid> <seconds>: 0 as soon as the process is gone, 1 if it is still there afterwards.
_stop_wait() {
  local pid="$1" left=$(( $2 * 5 ))
  while (( left-- > 0 )); do kill -0 "$pid" 2>/dev/null || return 0; sleep 0.2; done
  kill -0 "$pid" 2>/dev/null && return 1
  return 0
}

# stop_run <libdir> <pid> <force 0|1> <yes 0|1>: exit status 0 stopped, 1 refused or still running.
stop_run() {
  local lib="$1" pid="$2" force="$3" yes="$4" row group tty ttl wait="${_TERMAINDER_STOP_WAIT:-5}" before answer warn=""

  if (( pid <= 1 )); then stop_say "termainder: refusing pid $pid"; return 1; fi
  if _stop_is_ancestor "$pid"; then
    stop_say "termainder: pid $pid is this command or the shell or terminal it is running in, so it is not stopped"; return 1
  fi

  row="$(scan_collect | awk -v extra_agents="${TERMAINDER_AGENTS-}" -v extra_workers="${TERMAINDER_WORKERS-}" -f "$lib/scan.awk" | awk -F'\t' -v p="$pid" '$5 == p { print; exit }')"
  if [[ -z "$row" ]]; then
    stop_say "termainder: pid $pid is not something termainder tracks. Run 'termainder status' to see what can be stopped."; return 1
  fi
  IFS=$'\t' read -r _ group _ tty _ ttl _ <<< "$row"
  if [[ "$group" == idle ]]; then stop_say "termainder: pid $pid is an idle shell, not a running command"; return 1; fi

  if [[ "$(ps -o uid= -p "$pid" 2>/dev/null | tr -d ' ')" != "$(id -u)" ]]; then
    stop_say "termainder: pid $pid is not yours"; return 1
  fi
  if [[ "$(ps -o pgid= -p "$pid" 2>/dev/null | tr -d ' ')" != "$pid" ]]; then
    stop_say "termainder: pid $pid is not the leader of its own process group, so a signal could hit other programs"; return 1
  fi
  before="$(ps -p "$pid" -o lstart= 2>/dev/null)"
  [[ -n "$before" ]] || { stop_say "termainder: pid $pid is already gone"; return 1; }

  if [[ "$yes" != 1 ]]; then
    if [[ ! -t 0 ]]; then
      stop_say "termainder: nobody to ask. Run it from a terminal, or add --yes to confirm in advance."; return 1
    fi
    [[ "$group" == agent ]] && warn=" It is a coding agent and may be in the middle of a task."
    printf 'Stop %s (pid %s, in %s)?%s [y/N] ' "$ttl" "$pid" "$tty" "$warn" >&2
    read -r answer || answer=n
    [[ "$answer" == y || "$answer" == Y || "$answer" == yes ]] || { stop_say "Left running."; return 1; }
  fi

  # the last look: still the same process?
  if [[ "$(ps -p "$pid" -o lstart= 2>/dev/null)" != "$before" ]]; then
    stop_say "termainder: pid $pid changed while waiting, so nothing was sent"; return 1
  fi

  if [[ "$force" == 1 ]]; then
    kill -s TERM -- "-$pid" 2>/dev/null
    if ! _stop_wait "$pid" "$wait"; then kill -s KILL -- "-$pid" 2>/dev/null; _stop_wait "$pid" 2 || true; fi
  else
    kill -s INT -- "-$pid" 2>/dev/null
    _stop_wait "$pid" "$wait" || { stop_say "termainder: $ttl (pid $pid) is still running after Ctrl-C. Run again with --force to end it."; return 1; }
  fi
  if kill -0 "$pid" 2>/dev/null; then stop_say "termainder: $ttl (pid $pid) is still running"; return 1; fi
  stop_say "Stopped $ttl (pid $pid)."
}
