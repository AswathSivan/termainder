# termainder scanner: what is running in every terminal.
# Written to run under both zsh and bash. The only commands it runs are the
# two read-only ones in scan_collect; the rest is text in, text out.

# scan_tag_ps: mark each line of `ps` output as a process record (blank lines are dropped).
scan_tag_ps() { sed -e '/^[[:space:]]*$/d' -e 's/^/P /'; }

# scan_tag_ports: turn `lsof -F pn` output into "L <pid> <port>" records.
scan_tag_ports() {
  awk '
    /^p/ { pid = substr($0, 2); next }
    /^n/ { name = substr($0, 2); n = split(name, a, ":"); port = a[n]
           if (port ~ /^[0-9]+$/) print "L", pid, port }
  '
}

# scan_tag_cwds: turn `lsof -F pn` output for the cwd descriptor into
# "C <pid> <folder>" records, separated by tabs (a folder name may contain spaces).
scan_tag_cwds() {
  awk '/^p/ { pid = substr($0, 2); next } /^n/ { printf "C\t%s\t%s\n", pid, substr($0, 2) }'
}

# project_of <folder>: the name of the git repository the folder is in, or the
# folder's own name outside any repository. .git may be a file (worktrees, submodules).
project_of() {
  local d="$1"
  while [[ -n "$d" && "$d" != / ]]; do
    if [[ -e "$d/.git" ]]; then echo "${d##*/}"; return 0; fi
    d="${d%/*}"
  done
  d="${1##*/}"
  echo "${d:-/}"
}

# scan_collect: the raw facts, from macOS. lsof exits 1 when it finds nothing, which is not an error.
scan_collect() {
  local psout
  psout="$(ps -axo pid=,ppid=,pgid=,tpgid=,tty=,stat=,etime=,%cpu=,rss=,command=)" || return 1
  printf '%s\n' "$psout" | scan_tag_ps
  { lsof -nP -iTCP -sTCP:LISTEN -a -u "$(id -un)" -Fpn 2>/dev/null || true; } | scan_tag_ports
}

# scan_status <libdir> <table|json>: scan this Mac and print the result.
scan_status() {
  local lib="$1" fmt="$2" tab rows pids
  tab="$(printf '\t')"
  rows="$(scan_collect | awk -v extra_agents="${TERMAINDER_AGENTS-}" -v extra_workers="${TERMAINDER_WORKERS-}" -f "$lib/scan.awk" | sort -t "$tab" -k1,1n -k4,4 -k5,5n)" || return 1
  pids="$(printf '%s\n' "$rows" | awk -F'\t' 'NF { printf "%s%s", sep, $5; sep = "," }')"
  {
    printf '%s\n' "$rows" | awk -F'\t' 'NF { print "S\t" $0 }'
    if [[ -n "$pids" ]]; then
      { lsof -a -d cwd -Fpn -p "$pids" 2>/dev/null || true; } | scan_tag_cwds | while IFS="$tab" read -r _ pid folder; do
        printf 'J\t%s\t%s\t%s\n' "$pid" "$folder" "$(project_of "$folder")"
      done
    fi
  } | awk -F'\t' -v fmt="$fmt" -v now="$(date -u +%Y-%m-%dT%H:%M:%SZ)" -f "$lib/render.awk"
}
