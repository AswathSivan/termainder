#!/usr/bin/env bats
# The scanner: raw ps/lsof text in, one classified row per terminal session out.
# Pure text processing, tested on fixtures; no live Mac needed.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  FIX="$ROOT/test/fixtures/scan"
  AWK="$ROOT/lib/scan.awk"
  TAB="$(printf '\t')"
  # shellcheck source=lib/scan.zsh
  source "$ROOT/lib/scan.zsh"
}

# scan_fixture: the full pipeline over the fixtures, in a stable order.
scan_fixture() {
  { scan_tag_ps < "$FIX/ps.txt"; scan_tag_ports < "$FIX/lsof_ports.txt"; } \
    | awk -f "$AWK" | sort -t "$TAB" -k4,4 -k5,5n
}

# Columns: 1 rank, 2 group, 3 kind, 4 tty, 5 pid, 6 title, 7 app, 8 elapsed, 9 cpu, 10 mem_mb, 11 ports, 12 agent
brief() { awk -F'\t' -v OFS='|' '{print $2,$3,$4,$5,$6,$7,$11,$12}'; }

# title_of <command line>: the title for one foreground command.
title_of() {
  printf 'P 900 1 900 900 ttys099 S+ 00:10 0.0 1000 %s\n' "$1" | awk -f "$AWK" | awk -F'\t' '{print $6}'
}

@test "scan_tag_ports turns lsof field output into one record per port" {
  run scan_tag_ports < "$FIX/lsof_ports.txt"
  [ "$status" -eq 0 ]
  [ "$output" = "L 633 3000
L 633 3000
L 672 8000
L 710 49549
L 999 5555
L 612 59846" ]
}

@test "scan_tag_ps drops blank lines, so an empty ps never makes a phantom process" {
  run scan_tag_ps <<< ""
  [ -z "$output" ]
}

@test "scan_tag_ps marks each ps line" {
  run scan_tag_ps <<< "  612   611   612   612 ttys001  S+   02-08:05:45  26.6 158416 claude"
  [ "$output" = "P   612   611   612   612 ttys001  S+   02-08:05:45  26.6 158416 claude" ]
}

@test "the fixture produces one row per session, classified by the decided rules" {
  run bash -c "$(declare -f scan_fixture brief); ROOT='$ROOT' FIX='$FIX' AWK='$AWK' TAB='$TAB'; source '$ROOT/lib/scan.zsh'; scan_fixture | brief"
  [ "$status" -eq 0 ]
  [ "$output" = "agent|-|ttys001|612|claude|Terminal|-|claude
idle|-|ttys002|621|zsh|Terminal|-|-
server|server|ttys003|632|npm run dev|Terminal|3000|-
running|-|ttys004|642|make test|Terminal|-|-
idle|-|ttys005|651|zsh|Terminal|-|-
server|worker|ttys005|652|php artisan queue:work|Terminal|-|-
agent|-|ttys006|662|codex|Terminal|-|codex
idle|-|ttys007|671|zsh|Terminal|-|-
server|server|ttys007|672|python3|Terminal|8000|-
idle|-|ttys008|721|zsh|VS Code|-|-" ]
}

@test "processes with no terminal never become rows, even if they listen on a port" {
  out="$(scan_fixture)"
  [ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" -eq 10 ]
  [ -z "$(printf '%s\n' "$out" | awk -F'\t' '$5==710 || $5==715 || $5==700 || $5==999')" ]
}

@test "a plain background job is not a row: only servers, workers and agents are shown from the background" {
  out="$(scan_fixture)"
  [ -z "$(printf '%s\n' "$out" | awk -F'\t' '$5==653')" ]
  [ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" -eq 10 ]
}

@test "a background shell, login, and helper processes are not rows" {
  out="$(scan_fixture)"
  [ -z "$(printf '%s\n' "$out" | awk -F'\t' '$5==611 || $5==610 || $5==613 || $5==614 || $5==643')" ]
}

@test "rows carry a sort rank: agents, then servers, then running, then idle" {
  out="$(scan_fixture)"
  [ "$(printf '%s\n' "$out" | awk -F'\t' '$2=="agent"{print $1}' | sort -u)" = 1 ]
  [ "$(printf '%s\n' "$out" | awk -F'\t' '$2=="server"{print $1}' | sort -u)" = 2 ]
  [ "$(printf '%s\n' "$out" | awk -F'\t' '$2=="running"{print $1}' | sort -u)" = 3 ]
  [ "$(printf '%s\n' "$out" | awk -F'\t' '$2=="idle"{print $1}' | sort -u)" = 4 ]
}

@test "elapsed time is read from ps in seconds, for all three formats" {
  out="$(scan_fixture)"
  [ "$(printf '%s\n' "$out" | awk -F'\t' '$5==612{print $8}')" = 201945 ]   # 02-08:05:45
  [ "$(printf '%s\n' "$out" | awk -F'\t' '$5==632{print $8}')" = 83720 ]    # 23:15:20
  [ "$(printf '%s\n' "$out" | awk -F'\t' '$5==642{print $8}')" = 41 ]       # 00:41
}

@test "CPU and memory are summed over the whole foreground group" {
  out="$(scan_fixture)"
  # claude 26.6 + npm 0.0 + node 0.0; (158416 + 4560 + 5120) KB = 164 MB
  [ "$(printf '%s\n' "$out" | awk -F'\t' '$5==612{print $9 "|" $10}')" = "26.6|164" ]
  # npm run dev: its node child holds the CPU and memory
  [ "$(printf '%s\n' "$out" | awk -F'\t' '$5==632{print $9 "|" $10}')" = "12.0|503" ]
}

@test "an agent's own local port is not shown: ports belong to server rows only" {
  # the fixture has claude (612) listening on 59846, as real agents do for their own tooling
  [ "$(scan_fixture | awk -F'\t' '$5==612{print $2 "|" $11}')" = "agent|-" ]
}

@test "a port is listed once even when it is bound on IPv4 and IPv6" {
  [ "$(scan_fixture | awk -F'\t' '$5==632{print $11}')" = 3000 ]
}

# --- titles: program plus up to two plain words, never flags or values -------

@test "title keeps a program and up to two plain words" {
  [ "$(title_of 'docker compose up -d')" = "docker compose up" ]
  [ "$(title_of 'git push origin main')" = "git push origin" ]
  [ "$(title_of 'npm run dev')" = "npm run dev" ]
}

@test "title stops at the first flag, so a flag's value can never leak" {
  [ "$(title_of 'curl -H "Authorization: Bearer SECRET123" https://example.com')" = curl ]
  [ "$(title_of 'mysql -pSECRET123 mydb')" = mysql ]
  [ "$(title_of 'node --inspect server.js')" = node ]
}

@test "title stops at anything that looks like a credential or a URL" {
  [ "$(title_of 'ssh user@host')" = ssh ]
  [ "$(title_of 'git clone https://user:pass@example.com/repo.git')" = "git clone" ]
  [ "$(title_of 'export TOKEN=abc123')" = export ]
}

@test "title shows only the file name of a path" {
  [ "$(title_of 'node /home/dev/projects/api/server.js')" = "node server.js" ]
  [ "$(title_of '/usr/bin/python3 /home/dev/run.py')" = "python3 run.py" ]
}

@test "title is capped in length" {
  long="$(printf 'a%.0s' {1..80})"
  t="$(title_of "tool $long")"
  [ "${#t}" -le 48 ]
  [ "${#t}" -ge 40 ]
}

# --- the agent registry -------------------------------------------------------

@test "agents are recognised by name, including behind a node or python runner" {
  [ "$(title_of 'claude')" = claude ]
  [ "$(title_of 'node /usr/local/bin/gemini --yolo')" = gemini ]
  [ "$(title_of 'python3 /usr/local/bin/aider --model x')" = aider ]
  [ "$(title_of 'opencode')" = opencode ]
}

@test "an agent row records which agent it is" {
  row="$(printf 'P 900 1 900 900 ttys099 S+ 00:10 0.0 1000 node /usr/local/bin/gemini\n' | awk -f "$AWK")"
  [ "$(printf '%s\n' "$row" | awk -F'\t' '{print $2 "|" $12}')" = "agent|gemini" ]
}

@test "a plain program that merely contains an agent name is not an agent" {
  [ "$(printf 'P 900 1 900 900 ttys099 S+ 00:10 0.0 1000 vim claude-notes.txt\n' | awk -f "$AWK" | awk -F'\t' '{print $2}')" = running ]
}

# --- the working folder and project name ------------------------------------

@test "scan_tag_cwds turns lsof output into folder records" {
  run scan_tag_cwds <<< "p612
fcwd
n/home/dev/my project
p632
fcwd
n/code/web"
  [ "$output" = "C	612	/home/dev/my project
C	632	/code/web" ]
}

@test "project_of: the name of the git repository the folder is in" {
  mkdir -p "$BATS_TEST_TMPDIR/repos/shop-api/.git" "$BATS_TEST_TMPDIR/repos/shop-api/src/deep"
  [ "$(project_of "$BATS_TEST_TMPDIR/repos/shop-api")" = shop-api ]
  [ "$(project_of "$BATS_TEST_TMPDIR/repos/shop-api/src/deep")" = shop-api ]
}

@test "project_of: a git worktree or submodule (.git as a file) counts too" {
  mkdir -p "$BATS_TEST_TMPDIR/repos/lib-x/sub"
  echo "gitdir: /elsewhere" > "$BATS_TEST_TMPDIR/repos/lib-x/.git"
  [ "$(project_of "$BATS_TEST_TMPDIR/repos/lib-x/sub")" = lib-x ]
}

@test "project_of: outside any repository, the folder name" {
  mkdir -p "$BATS_TEST_TMPDIR/plain/notes"
  [ "$(project_of "$BATS_TEST_TMPDIR/plain/notes")" = notes ]
}

@test "project_of: handles spaces, and a folder that no longer exists" {
  mkdir -p "$BATS_TEST_TMPDIR/web client/.git"
  [ "$(project_of "$BATS_TEST_TMPDIR/web client")" = "web client" ]
  [ "$(project_of "$BATS_TEST_TMPDIR/gone/away")" = away ]
}

@test "project_of: the root folder does not loop forever" {
  run project_of /
  [ "$status" -eq 0 ]
  [ -n "$output" ]
}

# --- extra agents and workers (from the config) --------------------------------

@test "extra agent names are recognised" {
  row="$(printf 'P 900 1 900 900 ttys099 S+ 00:10 0.0 1000 mytool --go\n' | awk -v extra_agents="other mytool" -f "$AWK")"
  [ "$(printf '%s\n' "$row" | awk -F'\t' '{print $2 "|" $12}')" = "agent|mytool" ]
  # without the setting it is just a running command
  [ "$(printf 'P 900 1 900 900 ttys099 S+ 00:10 0.0 1000 mytool --go\n' | awk -f "$AWK" | awk -F'\t' '{print $2}')" = running ]
}

@test "extra worker patterns are recognised" {
  line='P 901 1 901 900 ttys099 S 00:10 0.0 1000 myjob run --fast'
  [ "$(printf '%s\n' "$line" | awk -v extra_workers="otherjob myjob" -f "$AWK" | awk -F'\t' '{print $2 "|" $3}')" = "server|worker" ]
  # a background job with no such pattern is left out
  [ -z "$(printf '%s\n' "$line" | awk -f "$AWK")" ]
}

# --- port mode: who holds a port ---------------------------------------------------
# Columns: 1 pid, 2 title, 3 tty, 4 app, 5 elapsed, 6 cpu, 7 mem_mb, 8 leader pid, 9 leader title

port_rows() { { scan_tag_ps < "$FIX/ps.txt"; scan_tag_ports < "$FIX/lsof_ports.txt"; } | awk -v port="$1" -f "$AWK"; }

@test "port mode: a holder inside a terminal is reported with the command that started it" {
  [ "$(port_rows 3000)" = "$(printf '633\tnode next dev\tttys003\tTerminal\t83719\t11.8\t469\t632\tnpm run dev')" ]
}

@test "port mode: a holder that started itself has no separate starter" {
  [ "$(port_rows 8000)" = "$(printf '672\tpython3\tttys007\tTerminal\t3540\t0.1\t16\t-\t-')" ]
}

@test "port mode: a holder that is not in a terminal is found too, named by its program" {
  [ "$(port_rows 49549)" = "$(printf '710\tCode Helper (Plugin)\t-\t-\t435600\t0.5\t78\t-\t-')" ]
}

@test "port mode: an agent's own port is reported (status hides it, the lookup tells the truth)" {
  [ "$(port_rows 59846 | awk -F'\t' '{print $1 "|" $2 "|" $3}')" = "612|claude|ttys001" ]
}

@test "port mode: a port nobody holds, or whose holder is unknown, gives nothing" {
  [ -z "$(port_rows 5555)" ]
  [ -z "$(port_rows 1234)" ]
}

@test "port mode: a port number matches exactly, never as part of a longer one" {
  [ -z "$(port_rows 300)" ]
  [ -z "$(port_rows 3)" ]
  [ -z "$(port_rows 000)" ]
  [ -z "$(port_rows 80)" ]
  [ -n "$(port_rows 3000)" ]
}

@test "port mode: several processes can share a port" {
  out="$(printf 'P 11 1 11 11 ttys1 S+ 00:10 0.0 1000 nginx worker\nP 12 1 12 12 ttys1 S 00:10 0.0 1000 nginx worker\nL 11 8080\nL 12 8080\n' | awk -v port=8080 -f "$AWK" | awk -F'\t' '{print $1}' | tr '\n' ' ')"
  [ "$out" = "11 12 " ]
}

@test "port mode: a bad port value matches nothing" {
  [ -z "$(port_rows abc)" ]
}

@test "each row ends with the parent pid of its leader, which the watcher uses to tell a closed tab from an ended command" {
  out="$(scan_fixture)"
  [ "$(printf '%s\n' "$out" | awk -F'\t' '$5==612{print NF "|" $13}')" = "13|611" ]
  [ "$(printf '%s\n' "$out" | awk -F'\t' '$5==632{print $13}')" = 631 ]
  [ "$(printf '%s\n' "$out" | awk -F'\t' '$5==652{print $13}')" = 651 ]
}

@test "the scan leaves out the process group that is running it" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\nprintf "  7001 1 7001 7001 ttys050 S+ 00:10 0.0 1000 sleep 300\\n  %%s 1 %%s %%s ttys051 S+ 00:00 0.0 1000 bash termainder status\\n"  "$PPID_" "$PPID_" "$PPID_"\n' > "$BATS_TEST_TMPDIR/bin/ps"
  chmod +x "$BATS_TEST_TMPDIR/bin/ps"
  PPID_=$$ PATH="$BATS_TEST_TMPDIR/bin:$PATH" run scan_collect
  [[ "$output" == *"sleep 300"* ]]
  [[ "$output" != *"termainder status"* ]]
}
