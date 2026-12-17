# render.awk: scanner rows (S) and folder records (J) in, a table or JSON out.
# Run with -F'\t' -v fmt=table|json, and -v now=<ISO time> for JSON.
#
#   S rank group kind tty pid title app elapsed cpu mem_mb ports agent
#   J pid cwd project
#   F epoch duration exit tty app project title      (a finished command, from the history)
#   H pid title tty app elapsed cpu mem_mb starter_pid starter_title   (a holder of a port; -v fmt=port|portjson -v port=N -v hidden=0|1)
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

function ago(s) { return s < 60 ? s "s ago" : s < 3600 ? int(s / 60) "m ago" : int(s / 3600) "h ago" }
function took(d) { return d < 60 ? d "s" : int(d / 60) "m " (d % 60) "s" }

# epoch seconds to an ISO 8601 UTC time (days to civil date, after Howard Hinnant)
function iso(t,   z, era, doe, yoe, y, doy, mp, d, m, s) {
  s = t % 86400; z = int(t / 86400) + 719468
  era = int(z / 146097); doe = z - era * 146097
  yoe = int((doe - int(doe / 1460) + int(doe / 36524) - int(doe / 146096)) / 365)
  y = yoe + era * 400; doy = doe - (365 * yoe + int(yoe / 4) - int(yoe / 100))
  mp = int((5 * doy + 2) / 153); d = doy - int((153 * mp + 2) / 5) + 1; m = mp < 10 ? mp + 3 : mp - 9
  if (m <= 2) y++
  return sprintf("%04d-%02d-%02dT%02d:%02d:%02dZ", y, m, d, int(s / 3600), int((s % 3600) / 60), s % 60)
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
$1 == "H" {
  nh++
  HP[nh] = $2; HT[nh] = $3; HTTY[nh] = $4; HAPP[nh] = $5; HEL[nh] = $6; HCPU[nh] = $7; HMEM[nh] = $8; HLP[nh] = $9; HLT[nh] = $10
}
$1 == "F" {
  nf++
  FEP[nf] = $2; FDUR[nf] = $3; FEXIT[nf] = $4; FTTY[nf] = $5; FAPP[nf] = $6; FPROJ[nf] = $7; FTITLE[nf] = $8
}

END {
  if (fmt == "port") { port_text(); exit }
  if (fmt == "portjson") { port_json(); exit }
  if (fmt == "json") { json(); exit }
  if (n == 0 && nf == 0) { print "Nothing is running in a terminal."; exit }
  fmtline = "%-8s %-26s %-16s %-10s %-9s %-8s %-11s %-5s %s\n"
  printf fmtline, "GROUP", "TITLE", "PROJECT", "APP", "TTY", "UP", "PORT", "CPU", "MEM"
  for (i = 1; i <= n; i++) {
    g = (KIND[i] == "worker") ? "worker" : GROUP[i]
    pr = (PID[i] in PROJ) ? PROJ[PID[i]] : "-"
    printf fmtline, cut(g, 8), cut(TITLE[i], 26), cut(pr, 16), cut(APP[i], 10), cut(TTY[i], 9), cut(uptime(EL[i]), 8), cut(PORTS[i], 11), int(CPU[i] + 0.5) "%", memtxt(MEM[i])
  }
  for (i = 1; i <= nf; i++) {                     # finished commands end at the result column
    printf "%-8s %-26s %-16s %-10s %-9s %-8s %s\n", (FEXIT[i] == 0 ? "done" : "failed"), cut(FTITLE[i], 26), cut(FPROJ[i], 16), cut(FAPP[i], 10), cut(FTTY[i], 9), cut(ago(now_epoch - FEP[i]), 8), (FEXIT[i] == 0 ? "ok " : "exit " FEXIT[i] " ") took(FDUR[i])
  }
}

# the folder of a holder: its own, or its starter's. Only for something started in a terminal:
# a system or GUI process has a working folder too, but it is not a project.
function hkey(i) {
  if (HTTY[i] == "-") return ""
  return (HP[i] in PROJ) ? HP[i] : ((HLP[i] in PROJ) ? HLP[i] : "")
}

function port_text(   i, s, k) {
  if (nh == 0) {
    if (hidden + 0) print "Something is listening on port " port ", but it is not one of your processes. It may have been started with sudo or by the system, so termainder cannot see which."
    else print "Port " port " is free."
    return
  }
  print "Port " port " is in use by " nh " process" (nh > 1 ? "es" : "") "."
  for (i = 1; i <= nh; i++) {
    print ""
    printf "%s  (pid %s)  up %s  CPU %d%%  %s\n", HT[i], HP[i], uptime(HEL[i]), int(HCPU[i] + 0.5), memtxt(HMEM[i])
    if (HTTY[i] == "-") s = "not started from a terminal"
    else s = (HLT[i] != "-" ? "started by " HLT[i] " in " : "running in ") HTTY[i] " (" HAPP[i] ")"
    k = hkey(i)
    if (k != "") s = s ", project " PROJ[k]
    print "  " s
  }
}

function port_json(   i, k, term, by) {
  print "{"
  print "  \"schema\": 1,"
  print "  \"port\": " port ","
  print "  \"in_use\": " ((nh > 0 || hidden + 0) ? "true" : "false") ","
  print "  \"hidden_holder\": " ((nh == 0 && hidden + 0) ? "true" : "false") ","
  printf "  \"holders\": ["
  for (i = 1; i <= nh; i++) {
    k = hkey(i)
    term = (HTTY[i] == "-") ? "null" : "{\"app\":" jstr(HAPP[i]) ",\"tty\":\"/dev/" jesc(HTTY[i]) "\"}"
    by = (HLP[i] == "-") ? "null" : "{\"pid\":" HLP[i] ",\"title\":" jstr(HLT[i]) "}"
    printf "%s\n    {\"pid\":%s,\"title\":\"%s\",\"terminal\":%s,\"elapsed_seconds\":%s,\"cpu_percent\":%s,\"memory_mb\":%s,\"project\":%s,\"cwd\":%s,\"started_by\":%s}", (i > 1 ? "," : ""), HP[i], jesc(HT[i]), term, HEL[i], HCPU[i], HMEM[i], (k != "" ? jstr(PROJ[k]) : "null"), (k != "" ? jstr(CWD[k]) : "null"), by
  }
  print (nh ? "\n  ]" : "]")
  print "}"
}

function finished_json(j,   tty) {
  tty = (FTTY[j] == "-" || FTTY[j] == "") ? "null" : "\"/dev/" jesc(FTTY[j]) "\""
  printf "%s\n    {\"id\":\"%s:finished:%s\",\"group\":\"finished\",\"kind\":null,\"title\":\"%s\",\"project\":%s,\"cwd\":null,", (n + j > 1 ? "," : ""), jesc(FTTY[j]), FEP[j], jesc(FTITLE[j]), jstr(FPROJ[j])
  printf "\"terminal\":{\"app\":%s,\"tty\":%s},\"pid\":null,\"elapsed_seconds\":null,\"cpu_percent\":null,\"memory_mb\":null,\"listening_ports\":[],\"agent\":null,", jstr(FAPP[j]), tty
  printf "\"result\":{\"outcome\":\"%s\",\"exit_code\":%s,\"duration_seconds\":%s,\"finished_at\":\"%s\"}}", (FEXIT[j] == 0 ? "succeeded" : "failed"), FEXIT[j], FDUR[j], iso(FEP[j])
}

function json(   i, ports, np, k, plist, g) {
  print "{"
  print "  \"schema\": 1,"
  print "  \"generated_at\": \"" jesc(now) "\","
  printf "  \"sessions\": ["
  for (i = 1; i <= n + nf; i++) {
    if (i > n) { finished_json(i - n); continue }
    plist = ""
    if (PORTS[i] != "-") { np = split(PORTS[i], ports, ","); for (k = 1; k <= np; k++) plist = plist (k > 1 ? "," : "") ports[k] }
    g = (PID[i] in PROJ)
    printf "%s\n    {\"id\":\"%s:%s\",\"group\":\"%s\",\"kind\":%s,\"title\":\"%s\",\"project\":%s,\"cwd\":%s,", (i > 1 ? "," : ""), jesc(TTY[i]), PID[i], jesc(GROUP[i]), jstr(KIND[i]), jesc(TITLE[i]), g ? jstr(PROJ[PID[i]]) : "null", g ? jstr(CWD[PID[i]]) : "null"
    printf "\"terminal\":{\"app\":\"%s\",\"tty\":\"/dev/%s\"},\"pid\":%s,\"elapsed_seconds\":%s,\"cpu_percent\":%s,\"memory_mb\":%s,\"listening_ports\":[%s],\"agent\":%s,\"result\":null}", jesc(APP[i]), jesc(TTY[i]), PID[i], EL[i], CPU[i], MEM[i], plist, jstr(AGENT[i])
  }
  print (n + nf ? "\n  ]" : "]")
  print "}"
}
