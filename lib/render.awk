# render.awk: scanner rows (S) and folder records (J) in, a table or JSON out.
# Run with -F'\t' -v fmt=table|json, and -v now=<ISO time> for JSON.
#
#   S rank group kind tty pid title app elapsed cpu mem_mb ports agent
#   J pid cwd project
#
# JSON carries only the safe row title, never a full command line.

function cut(s, w) { return length(s) > w ? substr(s, 1, w - 1) "~" : s }

function uptime(s,   h, m, d) {
  if (s < 60) return "0:" (s < 10 ? "0" : "") s
  if (s < 3600) return int(s / 60) "m"
  h = int(s / 3600); m = int((s % 3600) / 60)
  if (s < 86400) return h "h " (m < 10 ? "0" : "") m "m"
  d = int(s / 86400); return d "d " (h % 24) "h"
}

function memtxt(m) { return m >= 1024 ? sprintf("%.1fG", m / 1024) : m "M" }

# JSON string escaping, character by character (gsub replacement rules differ between awks).
function jesc(s,   i, c, out) {
  out = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == "\\") out = out "\\\\"
    else if (c == "\"") out = out "\\\""
    else if (c < " ") out = out " "
    else out = out c
  }
  return out
}
function jstr(s) { return s == "" || s == "-" ? "null" : "\"" jesc(s) "\"" }

$1 == "S" {
  n++
  GROUP[n] = $3; KIND[n] = $4; TTY[n] = $5; PID[n] = $6; TITLE[n] = $7; APP[n] = $8
  EL[n] = $9; CPU[n] = $10; MEM[n] = $11; PORTS[n] = $12; AGENT[n] = $13
}
$1 == "J" { CWD[$2] = $3; PROJ[$2] = $4 }

END {
  if (fmt == "json") { json(); exit }
  if (n == 0) { print "Nothing is running in a terminal."; exit }
  fmtline = "%-8s %-26s %-16s %-10s %-9s %-8s %-11s %-5s %s\n"
  printf fmtline, "GROUP", "TITLE", "PROJECT", "APP", "TTY", "UP", "PORT", "CPU", "MEM"
  for (i = 1; i <= n; i++) {
    g = (KIND[i] == "worker") ? "worker" : GROUP[i]
    pr = (PID[i] in PROJ) ? PROJ[PID[i]] : "-"
    printf fmtline, cut(g, 8), cut(TITLE[i], 26), cut(pr, 16), cut(APP[i], 10), cut(TTY[i], 9), cut(uptime(EL[i]), 8), cut(PORTS[i], 11), int(CPU[i] + 0.5) "%", memtxt(MEM[i])
  }
}

function json(   i, ports, np, k, plist, g) {
  print "{"
  print "  \"schema\": 1,"
  print "  \"generated_at\": \"" jesc(now) "\","
  printf "  \"sessions\": ["
  for (i = 1; i <= n; i++) {
    plist = ""
    if (PORTS[i] != "-") { np = split(PORTS[i], ports, ","); for (k = 1; k <= np; k++) plist = plist (k > 1 ? "," : "") ports[k] }
    g = (PID[i] in PROJ)
    printf "%s\n    {\"id\":\"%s:%s\",\"group\":\"%s\",\"kind\":%s,\"title\":\"%s\",\"project\":%s,\"cwd\":%s,", (i > 1 ? "," : ""), jesc(TTY[i]), PID[i], jesc(GROUP[i]), jstr(KIND[i]), jesc(TITLE[i]), g ? jstr(PROJ[PID[i]]) : "null", g ? jstr(CWD[PID[i]]) : "null"
    printf "\"terminal\":{\"app\":\"%s\",\"tty\":\"/dev/%s\"},\"pid\":%s,\"elapsed_seconds\":%s,\"cpu_percent\":%s,\"memory_mb\":%s,\"listening_ports\":[%s],\"agent\":%s}", jesc(APP[i]), jesc(TTY[i]), PID[i], EL[i], CPU[i], MEM[i], plist, jstr(AGENT[i])
  }
  print (n ? "\n  ]" : "]")
  print "}"
}
