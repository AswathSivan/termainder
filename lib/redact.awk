# redact.awk: replace secret-looking parts of each input line with [redacted].
#
# Best effort, tuned to leave ordinary commands alone. It handles both the typed
# form (with quotes) and the form ps prints (quotes lost). A secret passed as a
# bare positional argument cannot be recognised by any rule here.

function secretish(name,   l, t) {
  l = tolower(name)
  for (i_ = 1; i_ <= NW; i_++) if (index(l, WORD[i_])) return 1
  if (l ~ /(^|[_.-])pass(word)?([_.-]|$)/) return 1
  t = l; gsub(/auth_sock/, "", t)
  if (t ~ /(^|[_.-])auth([_.-]|$)/) return 1
  if (l ~ /[a-z0-9][_-]key$/) return 1
  return 0
}

function namechar(c) { return c ~ /[A-Za-z0-9_.-]/ }

# credentials in a URL: user:password@, or a token used as the user name
function redact_url(s,   out, pos, st, ln, m, p, info) {
  out = ""; pos = 1
  while (match(substr(s, pos), /[A-Za-z][A-Za-z0-9+.-]*:\/\/[^\/@ \t"']+@/)) {
    st = RSTART; ln = RLENGTH
    m = substr(s, pos + st - 1, ln)
    p = index(m, "://") + 2
    info = substr(m, p + 1, length(m) - p - 1)
    if (index(info, ":") || length(info) >= 8) m = substr(m, 1, p) R "@"
    out = out substr(s, pos, st - 1) m
    pos = pos + st - 1 + ln
  }
  return out substr(s, pos)
}

# well-known token shapes, anywhere, with a boundary so a word is never cut
function redact_shapes(s,   i, out, pos, st, ln, m, lead) {
  for (i = 1; i <= NSH; i++) {
    out = ""; pos = 1
    while (match(substr(s, pos), "(^|[^A-Za-z0-9_-])" SHAPE[i])) {
      st = RSTART; ln = RLENGTH
      m = substr(s, pos + st - 1, ln)
      lead = (m ~ /^[^A-Za-z0-9]/) ? substr(m, 1, 1) : ""
      out = out substr(s, pos, st - 1) lead R
      pos = pos + st - 1 + ln
    }
    s = out substr(s, pos)
  }
  return s
}

# Authorization, API key and cookie headers: "Name: value" or "Name=value"
function redact_headers(s,   i, h, out, pos, lc, ms, vs, rest, vl) {
  for (i = 1; i <= NH; i++) {
    h = HDR[i]; out = ""; pos = 1
    while (1) {
      lc = tolower(substr(s, pos))
      if (!match(lc, h "[ ]*[:=][ ]*")) break
      ms = pos + RSTART - 1; vs = ms + RLENGTH
      rest = tolower(substr(s, vs)); vl = 0
      if (h == "authorization") {
        if (match(rest, /^(bearer|basic|token|digest|negotiate|apikey)[ ]+[^ "']+/)) vl = RLENGTH
        else if (match(rest, /^[^ "']+/)) vl = RLENGTH
      } else if (h == "cookie") {
        if (match(rest, /^[^"']*/)) vl = RLENGTH
      } else if (match(rest, /^[^ "']+/)) vl = RLENGTH
      out = out substr(s, pos, vs - pos) R
      pos = vs + vl
    }
    s = out substr(s, pos)
  }
  return s
}

# "password": "value" inside a JSON body
function redact_json(s,   out, pos, st, ln, seg, name, vs, e) {
  out = ""; pos = 1
  while (match(substr(s, pos), /"[A-Za-z0-9_.-]+"[ ]*:[ ]*"/)) {
    st = RSTART; ln = RLENGTH
    seg = substr(s, pos + st - 1, ln)
    name = seg; sub(/^"/, "", name); sub(/".*$/, "", name)
    vs = pos + st - 1 + ln
    if (secretish(name)) {
      e = index(substr(s, vs), "\"")
      out = out substr(s, pos, vs - pos) R
      pos = e ? vs + e - 1 : length(s) + 1
    } else {
      out = out substr(s, pos, vs - pos)
      pos = vs
    }
  }
  return out substr(s, pos)
}

# NAME=value where NAME looks secret: env prefixes, --flag=value, query strings, connection strings
function redact_assign(s,   out, pos, j, k, name, vs, ve, c, e) {
  out = ""; pos = 1
  while ((j = index(substr(s, pos), "=")) > 0) {
    j += pos - 1
    k = j
    while (k > pos && namechar(substr(s, k - 1, 1))) k--
    name = substr(s, k, j - k)
    vs = j + 1
    if (name != "" && secretish(name)) {
      c = substr(s, vs, 1)
      if (c == "\"" || c == "'") { e = index(substr(s, vs + 1), c); ve = e ? vs + e : length(s) }
      else { ve = vs - 1; while (ve < length(s) && substr(s, ve + 1, 1) !~ /[ \t;&"']/) ve++ }
      out = out substr(s, pos, vs - pos) R
      pos = ve + 1
    } else {
      out = out substr(s, pos, j - pos + 1)
      pos = j + 1
    }
  }
  return out substr(s, pos)
}

# the value after a flag, separated by spaces: "--token VALUE", "-p VALUE", "-u user:VALUE"
function redact_next(s, flagre, keepcolon,   out, pos, lc, st, ln, vs, c, e, ve, val) {
  out = ""; pos = 1
  while (1) {
    lc = substr(s, pos)   # flags are case-sensitive: -N and -n are different options
    if (!match(lc, "(^| )" flagre "[ ]+")) break
    st = RSTART; ln = RLENGTH
    vs = pos + st - 1 + ln
    c = substr(s, vs, 1)
    if (c == "" || c == "-") { out = out substr(s, pos, vs - pos); pos = vs; continue }
    if (c == "\"" || c == "'") { e = index(substr(s, vs + 1), c); ve = e ? vs + e : length(s) }
    else { ve = vs - 1; while (ve < length(s) && substr(s, ve + 1, 1) !~ /[ \t]/) ve++ }
    val = substr(s, vs, ve - vs + 1)
    if (keepcolon) {
      if (!index(val, ":")) { out = out substr(s, pos, ve - pos + 1); pos = ve + 1; continue }
      out = out substr(s, pos, vs - pos) substr(val, 1, index(val, ":")) R
    } else out = out substr(s, pos, vs - pos) R
    pos = ve + 1
  }
  return out substr(s, pos)
}

# the program a line runs: the first word that is not NAME=value, without its path
function prog_of(s,   a, n, i, b) {
  n = split(s, a, " ")
  for (i = 1; i <= n; i++) {
    if (index(a[i], "=")) continue
    b = a[i]; sub(/^.*\//, "", b); return tolower(b)
  }
  return ""
}

function redact(s,   p, i, out, pos, st, ln) {
  s = redact_url(s)
  s = redact_shapes(s)
  s = redact_headers(s)
  s = redact_json(s)
  s = redact_assign(s)
  for (i = 1; i <= NF2; i++) s = redact_next(s, FLAG[i], 0)
  p = prog_of(s)
  if (p ~ /^(mysql|mysqldump|mysqladmin|mysqlpump|mariadb|mariadb-dump)$/) {
    out = ""; pos = 1
    while (match(substr(s, pos), /(^| )-p[^ ]+/)) {
      st = RSTART; ln = RLENGTH
      out = out substr(s, pos, st - 1) (substr(s, pos + st - 1, 1) == " " ? " " : "") "-p" R
      pos = pos + st - 1 + ln
    }
    s = out substr(s, pos)
  }
  if (p == "sshpass") s = redact_next(s, "-p", 0)
  if (p == "ssh-keygen") s = redact_next(s, "-N", 0)
  if (p == "docker" && s ~ /(^| )login( |$)/) s = redact_next(s, "-p", 0)
  if (p == "redis-cli") s = redact_next(s, "-a", 0)
  if (p ~ /^(curl|http|https|xh)$/) { s = redact_next(s, "(-u|--user|--proxy-user)", 1) }
  # openssl: -pass pass:VALUE
  out = ""; pos = 1
  while (match(substr(s, pos), /(^| )pass:[^ ]+/)) {
    st = RSTART; ln = RLENGTH
    out = out substr(s, pos, st - 1) (substr(s, pos + st - 1, 1) == " " ? " " : "") "pass:" R
    pos = pos + st - 1 + ln
  }
  return out substr(s, pos)
}

BEGIN {
  R = "[redacted]"
  NW = split("secret token password passwd passphrase credential apikey api_key api-key accesskey access_key privatekey private_key signingkey signing_key", WORD, " ")
  NF2 = split("--password --passwd --pass --token --secret --api-key --apikey --access-token --auth-token --client-secret --passphrase --bearer --authorization --credentials", FLAG, " ")
  NH = split("authorization x-api-key x-auth-token x-access-token api-key cookie", HDR, " ")
  i = 0
  SHAPE[++i] = "gh[pousr]_[A-Za-z0-9]{20,}"
  SHAPE[++i] = "github_pat_[A-Za-z0-9_]{20,}"
  SHAPE[++i] = "sk-[A-Za-z0-9_-]{20,}"
  SHAPE[++i] = "(AKIA|ASIA)[0-9A-Z]{16}"
  SHAPE[++i] = "xox[abprs]-[A-Za-z0-9-]{10,}"
  SHAPE[++i] = "AIza[0-9A-Za-z_-]{30,}"
  SHAPE[++i] = "glpat-[A-Za-z0-9_-]{20,}"
  SHAPE[++i] = "npm_[A-Za-z0-9]{30,}"
  SHAPE[++i] = "eyJ[A-Za-z0-9_-]{8,}\\.[A-Za-z0-9_-]{8,}\\.[A-Za-z0-9_-]{8,}"
  NSH = i
}

{ print redact($0) }
