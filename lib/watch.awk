# The watcher's step: what was tracked before + what was observed + the clock in, events + new state out.
# Pure text. Run with -F'\t' and: -v now= -v prev= (empty on the first cycle) -v threshold= -v grace=
# -v gap= (a longer pause than this means the Mac slept) -v ignore="vim less ..."
#
# In (one record per line):
#   F                                   a full scan follows as R records
#   R <scan row: rank group kind tty pid title app elapsed cpu mem ports agent ppid>
#   T key tty pid ppid start title group kind app state gone_since last_seen    (tracked, from last time)
#   D pid                               a tracked process or shell that is no longer alive
#   H tty epoch                         the zsh plugin reported a finished command in this terminal
#   N epoch                             an announcement sent earlier
# Out: T (new state), PENDING 0|1, PIDS "...", N, NOTIFY event tty title seconds,
#      GROUP event count summary, SUPPRESSED count

function abs(x) { return x < 0 ? -x : x }
function has(w,   a) { split(w, a, " "); return a[1] in IGN }

BEGIN {
  FS = "\t"
  n = split(ignore, a, " "); for (i = 1; i <= n; i++) IGN[a[i]] = 1
  MAXTRACK = 200; WINDOW = 60; MAXPERWINDOW = 5; MAXSINGLE = 3
}
$1 == "F" { full = 1 }
$1 == "D" { dead[$2] = 1 }
$1 == "H" { if (!($2 in hist) || $3 > hist[$2]) hist[$2] = $3 }
$1 == "N" { past[++np] = $2 }
$1 == "R" { nr++; rg[nr] = $3; rk[nr] = $4; rt[nr] = $5; rp[nr] = $6; rl[nr] = $7; re[nr] = $9; rpp[nr] = $14; rowof[$6] = nr }
$1 == "T" {
  nt++; tty[nt] = $3; pid[nt] = $4; ppid[nt] = $5; st[nt] = $6; ttl[nt] = $7; grp[nt] = $8; knd[nt] = $9
  app[nt] = $10; state[nt] = $11; gone[nt] = $12; last[nt] = $13
}

END {
  if (prev != "" && now - prev > gap) nt = 0          # the Mac slept: relearn, report nothing

  # 1. what happened to what we track
  for (i = 1; i <= nt; i++) {
    if (full) alive = ((pid[i] in rowof) && abs((now - re[rowof[pid[i]]]) - st[i]) <= 5)
    else alive = !(pid[i] in dead)
    if (alive) { state[i] = "alive"; last[i] = now; haspid[pid[i]] = 1 }
    else if (state[i] == "alive") { state[i] = "pending"; gone[i] = now }
  }

  # 2. what has been gone long enough to decide about
  for (i = 1; i <= nt; i++) {
    keep[i] = 1
    if (state[i] != "pending" || now - gone[i] < grace) continue
    keep[i] = 0
    if (ppid[i] in dead) continue                                        # the tab was closed
    if ((tty[i] in hist) && hist[tty[i]] >= last[i] - 2) continue        # the zsh plugin already told you
    if (grp[i] == "server" && full) {                                    # a server that restarted itself
      for (r = 1; r <= nr; r++) if (rt[r] == tty[i] && rl[r] == ttl[i] && rp[r] != pid[i]) { keep[i] = -1; break }
      if (keep[i] == -1) { keep[i] = 0; continue }
    }
    ne++; etty[ne] = tty[i]; etl[ne] = ttl[i]; edur[ne] = last[i] - st[i]
    if (grp[i] == "server") att = 1
  }

  # 3. what is new to track
  for (i = 1; i <= nt; i++) if (keep[i]) tracked++
  for (r = 1; full && r <= nr; r++) {
    if (tracked >= MAXTRACK) break
    if (rg[r] != "agent" && rg[r] != "server" && rg[r] != "running") continue
    if (re[r] < threshold || has(rl[r]) || (rp[r] in haspid)) continue
    nt++; keep[nt] = 1; tracked++; haspid[rp[r]] = 1
    tty[nt] = rt[r]; pid[nt] = rp[r]; ppid[nt] = rpp[r]; st[nt] = now - re[r]; ttl[nt] = rl[r]
    grp[nt] = rg[r]; knd[nt] = rk[r]; app[nt] = "Terminal"; state[nt] = "alive"; gone[nt] = 0; last[nt] = now
  }

  # 4. say it: never more than a few announcements a minute, and a burst becomes one
  for (i = 1; i <= np; i++) if (now - past[i] < WINDOW) recent[++nk] = past[i]
  room = MAXPERWINDOW - nk
  if (ne > MAXSINGLE) {
    if (room > 0) {
      s = etl[1] ", " etl[2] ", " etl[3] " and " (ne - 3) " more"
      printf "GROUP\t%s\t%d\t%s\n", (att ? "attention" : "done"), ne, s
      recent[++nk] = now
    } else sup += ne
  } else {
    for (e = 1; e <= ne; e++) {
      if (room > 0) {
        printf "NOTIFY\t%s\t%s\t%s\t%d\n", (att ? "attention" : "done"), etty[e], etl[e], edur[e]
        recent[++nk] = now; room--
      } else sup++
    }
  }
  if (sup) printf "SUPPRESSED\t%d\n", sup
  for (i = 1; i <= nk; i++) printf "N\t%s\n", recent[i]

  # 5. new state
  for (i = 1; i <= nt; i++) {
    if (!keep[i]) continue
    printf "T\t%s:%s:%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n", tty[i], pid[i], st[i], tty[i], pid[i], ppid[i], st[i], ttl[i], grp[i], knd[i], app[i], state[i], gone[i], last[i]
    if (state[i] == "pending") pend = 1
    P[pid[i]] = 1; P[ppid[i]] = 1
  }
  printf "PENDING\t%d\n", pend + 0
  m = 0; for (p in P) if (p + 0 > 0) A[++m] = p + 0
  for (i = 2; i <= m; i++) { v = A[i]; j = i - 1; while (j > 0 && A[j] > v) { A[j + 1] = A[j]; j-- } A[j + 1] = v }
  out = ""; for (i = 1; i <= m; i++) out = out (i > 1 ? " " : "") A[i]
  printf "PIDS\t%s\n", out
}
