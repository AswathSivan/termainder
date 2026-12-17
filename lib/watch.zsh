# termainder watch: notice that something you were running has ended, with no hook in the shell.
# The decisions are in watch.awk. This file gathers the facts (ps, lsof, kill -0) and sends the banners.
# Runs under bash 3.2 and zsh. Needs scan, redact, history, focus, decision and notify sourced.
#
# Cost: a quiet cycle asks only "is this pid alive?" with the kill built-in. The full scan (ps + lsof)
# runs every 30 seconds, and every cycle while something is waiting out its grace period.

_W_STATE=""     # T and N records carried from one cycle to the next (kept in memory: a restart relearns silently)
_W_PIDS=""      # processes and shells to ask "alive?" about
_W_PREV=""      # when the last cycle ran
_W_FULL_AT=0    # when the last full scan ran
_W_PENDING=0    # 1 while something waits out its grace period
_W_LOCK=""

watch_log() { printf 'termainder: %s\n' "$*" >&2; }

# watch_lock <dir>: one watcher at a time. A lock left by a crash, or whose pid now belongs to some other
# program, is taken over. shortcut: two watchers started in the same instant can still both win, add flock then.
watch_lock() {
  local dir="$1" pid
  (umask 077; mkdir -p "$dir") || return 1
  chmod 700 "$dir" 2>/dev/null || true
  if ! mkdir "$dir/watch.lock" 2>/dev/null; then
    pid="$(cat "$dir/watch.lock/pid" 2>/dev/null || true)"
    if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null && [[ "$(ps -p "$pid" -o command= 2>/dev/null)" == *termainder* ]]; then
      watch_log "watch is already running (pid $pid)"
      return 1
    fi
    rm -rf "${dir:?}/watch.lock"
    mkdir "$dir/watch.lock" 2>/dev/null || { watch_log "could not take the watch lock in $dir"; return 1; }
  fi
  _W_LOCK="$dir/watch.lock"
  echo "$$" > "$_W_LOCK/pid"
}

watch_unlock() {
  [[ -z "$_W_LOCK" ]] || rm -rf "$_W_LOCK"
  _W_LOCK=""
  return 0
}

# watch_announce <libdir> <event> <tty> <title> <seconds>
watch_announce() {
  local lib="$1" event="$2" tty="$3" ttl="$4" dur="$5" safe title focused
  safe="$(redact_command "$lib" "$ttl")"
  focused="$(focus_flag "/dev/$tty")"
  TERMAINDER_THRESHOLD=0 should_notify "$dur" 0 "$safe" "$focused" || return 0
  title="⏹ Stopped"; [[ "$event" == attention ]] && title="🔔 Stopped"
  watch_log "stopped: $safe"
  send_notification "$title" "$(format_body "$safe" "$dur" 0)" "$(sound_for "$event")"
}

# watch_announce_group <libdir> <event> <count> <summary>
watch_announce_group() {
  local safe; safe="$(redact_command "$1" "$4")"
  watch_log "$3 stopped: $safe"
  send_notification "⏹ $3 things stopped" "$(truncate_text "$safe")" "$(sound_for "$2")"
}

# watch_cycle <libdir>: look, decide, announce.
watch_cycle() {
  local lib="$1" now full=0 input="" pid out line kind rest event tty ttl dur psdata thr
  now="$(date +%s)"
  if (( now - _W_FULL_AT >= 30 )) || [[ "$_W_PENDING" == 1 ]]; then full=1; config_refresh 2>/dev/null || true; fi
  if [[ -z "$_W_STATE" && "$full" == 0 ]]; then _W_PREV="$now"; return 0; fi

  input="$_W_STATE"
  for pid in $_W_PIDS; do kill -0 "$pid" 2>/dev/null || input+="D"$'\t'"$pid"$'\n'; done
  if [[ "$_W_PENDING" == 1 ]] && history_enabled; then
    input+="$(history_read "$now" | awk -F'\t' 'NF { t = $4; sub("^/dev/", "", t); print "H\t" t "\t" $1 }')"$'\n'
  fi
  if [[ "$full" == 1 ]]; then
    if psdata="$(scan_collect)"; then
      input+="F"$'\n'
      input+="$(printf '%s\n' "$psdata" | awk -v extra_agents="${TERMAINDER_AGENTS-}" -v extra_workers="${TERMAINDER_WORKERS-}" -f "$lib/scan.awk" | awk -F'\t' 'NF { print "R\t" $0 }')"$'\n'
      _W_FULL_AT="$now"
    fi
  fi

  thr="${TERMAINDER_THRESHOLD:-10}"; [[ "$thr" =~ ^[0-9]+$ ]] || thr=10
  out="$(printf '%s' "$input" | awk -F'\t' -v now="$now" -v prev="$_W_PREV" -v threshold="$thr" \
    -v grace="${_TERMAINDER_WATCH_GRACE:-10}" -v gap=60 -v ignore="${TERMAINDER_IGNORE-vim less ssh top}" -f "$lib/watch.awk")" || { _W_PREV="$now"; return 0; }
  _W_PREV="$now"

  _W_STATE=""
  while IFS= read -r line; do
    kind="${line%%$'\t'*}"; rest="${line#*$'\t'}"
    case "$kind" in
      T | N) _W_STATE+="$line"$'\n' ;;
      PENDING) _W_PENDING="$rest" ;;
      PIDS) _W_PIDS="$rest" ;;
      NOTIFY) IFS=$'\t' read -r event tty ttl dur <<< "$rest"; watch_announce "$lib" "$event" "$tty" "$ttl" "$dur" ;;
      GROUP) IFS=$'\t' read -r event dur ttl <<< "$rest"; watch_announce_group "$lib" "$event" "$dur" "$ttl" ;;
      SUPPRESSED) watch_log "$rest more stopped, not announced (limit: 5 a minute)" ;;
    esac
  done <<< "$out"
}

# watch_run <libdir> <interval seconds> <cycles, 0 = until stopped>
watch_run() {
  local lib="$1" interval="$2" cycles="$3" n=0
  watch_lock "$(history_dir)" || return 1
  trap 'watch_unlock; exit 0' INT TERM
  trap watch_unlock EXIT
  watch_log "watching every ${interval}s. Press Ctrl-C to stop."
  while :; do
    watch_cycle "$lib"
    n=$((n + 1))
    if (( cycles > 0 && n >= cycles )); then break; fi
    sleep "$interval" & wait $!      # in the background so a signal ends the wait at once
  done
}
