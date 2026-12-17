# scan.awk: classify what is running in each terminal. Pure: records in, rows out.
#
# Input, one record per line:
#   P pid ppid pgid tpgid tty stat etime cpu rss command...   (from ps)
#   L pid port                                                (a listening TCP port)
# Output, tab separated, one row per terminal session or background job:
#   rank group kind tty pid title app elapsed cpu mem_mb ports agent
# Empty fields are written as "-". Only processes attached to a terminal count.

function rest(n,   i, s) { s = $n; for (i = n + 1; i <= NF; i++) s = s " " $i; return s }
function base(p,   n, a) { n = split(p, a, "/"); return a[n] }
function dash(s) { return s == "" ? "-" : s }
function prog(cmd,   a, b) { split(cmd, a, " "); b = base(a[1]); sub(/^-/, "", b); return b }

# ps elapsed time: [[dd-]hh:]mm:ss
function secs(e,   a, d, n, h, m, s) {
  d = 0
  if (index(e, "-")) { split(e, a, "-"); d = a[1]; e = a[2] }
  n = split(e, a, ":")
  if (n == 3) { h = a[1]; m = a[2]; s = a[3] }
  else if (n == 2) { h = 0; m = a[1]; s = a[2] }
  else { h = 0; m = 0; s = a[1] }
  return ((d * 24 + h) * 60 + m) * 60 + s
}

# A shell with no script or command argument is waiting at a prompt.
function idle_shell(cmd,   n, a, i) {
  if (!(prog(cmd) in SHELL)) return 0
  n = split(cmd, a, " ")
  for (i = 2; i <= n; i++) if (a[i] !~ /^-/) return 0
  return 1
}

function is_runner(b) { return (b in RUNNER) || b ~ /^python[0-9.]*$/ }

# The agent a command line runs, or "": by program name, or by script name behind a runner.
function agent_of(cmd,   n, a, i, b, c) {
  n = split(cmd, a, " ")
  b = base(a[1]); sub(/^-/, "", b)
  if (is_runner(b)) {
    c = ""
    for (i = 2; i <= n; i++) if (a[i] !~ /^-/) { c = base(a[i]); sub(/\.(m?js|py|rb)$/, "", c); break }
    b = c
  }
  return (b in AGENT) ? b : ""
}

# The row title: the program plus up to two plain words. It stops at the first
# flag, assignment, credential or URL, so a value can never leak into it.
function title(cmd,   n, a, i, out, tok, nw) {
  n = split(cmd, a, " ")
  out = base(a[1]); sub(/^-/, "", out); nw = 0
  for (i = 2; i <= n && nw < 2; i++) {
    tok = a[i]
    if (tok ~ /^-/ || tok ~ /=/ || tok ~ /@/ || tok ~ /:\/\// || tok ~ /^["']/) break
    out = out " " base(tok); nw++
  }
  return substr(out, 1, 48)
}

# Which terminal application hosts this process: walk up until one is recognised.
function app_of(pid,   p, d, c, i) {
  p = pid
  for (d = 0; d < 40 && (p in CMD); d++) {
    c = CMD[p]
    for (i = 1; i <= NAPP; i++) if (index(c, APAT[i])) return ANAME[i]
    p = PP[p]
  }
  return "other"
}

function is_worker(cmd,   i) { for (i = 1; i <= NW; i++) if (index(cmd, WPAT[i])) return 1; return 0 }

# the name of a program that is not in a terminal: its path without arguments, then the last part
function procname(cmd,   i, c) {
  c = cmd; i = index(c, " -")
  if (i) c = substr(c, 1, i - 1)
  return substr(base(c), 1, 48)
}

function holds(p, prt,   n, a, i) { n = split(PORTS[p], a, " "); for (i = 1; i <= n; i++) if (a[i] == prt) return 1; return 0 }

# -v port=N: who listens on that port, instead of the usual rows. Any process counts, in a
# terminal or not. Output: pid title tty app elapsed cpu mem_mb starter_pid starter_title
function port_report(   i, p, t, tty, app, ld, ldt) {
  for (i = 1; i <= NP; i++) {
    p = PIDS[i]
    if (!holds(p, port)) continue
    tty = TTY[p]; app = ""; ld = ""; ldt = ""
    if (tty == "??") { t = procname(CMD[p]); tty = "" }
    else {
      t = title(CMD[p]); app = app_of(p); ld = PG[p]
      if (ld == p || !(ld in CMD) || TTY[ld] != TTY[p]) ld = ""
      else ldt = title(CMD[ld])
    }
    printf "%s\t%s\t%s\t%s\t%d\t%.1f\t%d\t%s\t%s\n", p, t, dash(tty), dash(app), secs(ET[p]), CPU[p], int(RSS[p] / 1024 + 0.5), dash(ld), dash(ldt)
  }
}

function emit(rank, group, kind, tty, pid, ttl, app, el, cpu, mem, ports, agent) {
  printf "%d\t%s\t%s\t%s\t%s\t%s\t%s\t%d\t%.1f\t%d\t%s\t%s\t%s\n", rank, group, dash(kind), tty, pid, ttl, app, el, cpu, int(mem / 1024 + 0.5), dash(ports), dash(agent), PP[pid]
}

BEGIN {
  n = split("claude codex gemini aider opencode cursor-agent copilot", a, " "); for (i = 1; i <= n; i++) AGENT[a[i]] = 1
  n = split("node ruby bun deno", a, " "); for (i = 1; i <= n; i++) RUNNER[a[i]] = 1
  n = split("zsh bash sh fish dash ksh tcsh", a, " "); for (i = 1; i <= n; i++) SHELL[a[i]] = 1
  NW = split("queue:work sidekiq celery horizon resque", WPAT, " ")
  n = split(extra_agents, a, " "); for (i = 1; i <= n; i++) AGENT[a[i]] = 1       # from the config file
  n = split(extra_workers, a, " "); for (i = 1; i <= n; i++) WPAT[++NW] = a[i]
  i = 0
  APAT[++i] = "/Terminal.app/";        ANAME[i] = "Terminal"
  APAT[++i] = "/iTerm.app/";           ANAME[i] = "iTerm2"
  APAT[++i] = "Visual Studio Code";    ANAME[i] = "VS Code"
  APAT[++i] = "/Cursor.app/";          ANAME[i] = "Cursor"
  APAT[++i] = "/Zed.app/";             ANAME[i] = "Zed"
  APAT[++i] = "/Ghostty.app/";         ANAME[i] = "Ghostty"
  APAT[++i] = "/Warp.app/";            ANAME[i] = "Warp"
  APAT[++i] = "/kitty.app/";           ANAME[i] = "kitty"
  APAT[++i] = "/Alacritty.app/";       ANAME[i] = "Alacritty"
  APAT[++i] = "/WezTerm.app/";         ANAME[i] = "WezTerm"
  APAT[++i] = "/Hyper.app/";           ANAME[i] = "Hyper"
  APAT[++i] = "JetBrains";             ANAME[i] = "JetBrains"
  NAPP = i
}

$1 == "P" {
  pid = $2; PP[pid] = $3; PG[pid] = $4; TP[pid] = $5; TTY[pid] = $6
  ET[pid] = $8; CPU[pid] = $9; RSS[pid] = $10; CMD[pid] = rest(11)
  PIDS[++NP] = pid
}

$1 == "L" {
  if (!(($2 SUBSEP $3) in SEEN)) { SEEN[$2, $3] = 1; PORTS[$2] = PORTS[$2] " " $3 }
}

END {
  if (port != "") { port_report(); exit }
  # group the terminal-attached processes by (tty, process group)
  for (i = 1; i <= NP; i++) {
    p = PIDS[i]
    if (TTY[p] == "??" || prog(CMD[p]) == "login") continue
    k = TTY[p] SUBSEP PG[p]
    if (!(k in MEMBERS)) KEYS[++NK] = k
    MEMBERS[k] = MEMBERS[k] " " p
  }
  for (g = 1; g <= NK; g++) {
    k = KEYS[g]
    nm = split(MEMBERS[k], mem, " ")
    leader = mem[1]
    split(k, kp, SUBSEP)
    if ((kp[2] in CMD) && TTY[kp[2]] == kp[1]) leader = kp[2]
    cmd = CMD[leader]
    fg = (PG[leader] == TP[leader])
    app = app_of(leader)
    el = secs(ET[leader])

    if (idle_shell(cmd)) {                       # a shell at its prompt
      if (fg) emit(4, "idle", "", TTY[leader], leader, title(cmd), app, el, CPU[leader], RSS[leader], "", "")
      continue
    }

    cpu = 0; rss = 0; ports = ""; nport = 0
    for (j = 1; j <= nm; j++) {                  # add up the whole group
      m = mem[j]; cpu += CPU[m]; rss += RSS[m]
      np = split(PORTS[m], pl, " ")
      for (q = 1; q <= np; q++) if (!(pl[q] in PSEEN)) { PSEEN[pl[q]] = 1; plist[++nport] = pl[q] }
    }
    for (a1 = 2; a1 <= nport; a1++) { v = plist[a1]; b1 = a1 - 1; while (b1 >= 1 && plist[b1] + 0 > v + 0) { plist[b1 + 1] = plist[b1]; b1-- } plist[b1 + 1] = v }
    for (q = 1; q <= nport; q++) ports = ports (q > 1 ? "," : "") plist[q]
    delete PSEEN; delete plist

    ag = agent_of(cmd)
    if (ag != "")            emit(1, "agent", "", TTY[leader], leader, ag, app, el, cpu, rss, "", ag)   # an agent's own ports are not a dev server
    else if (ports != "")    emit(2, "server", "server", TTY[leader], leader, title(cmd), app, el, cpu, rss, ports, "")
    else if (is_worker(cmd)) emit(2, "server", "worker", TTY[leader], leader, title(cmd), app, el, cpu, rss, "", "")
    else if (fg)             emit(3, "running", "", TTY[leader], leader, title(cmd), app, el, cpu, rss, "", "")
    # a background job that is not a server, worker or agent is skipped
  }
}
