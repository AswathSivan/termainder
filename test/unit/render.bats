#!/usr/bin/env bats
# Rendering: classified rows (and their folders) in, a table or JSON out. Pure text.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  RENDER="$ROOT/lib/render.awk"
  TAB="$(printf '\t')"
}

# S = a scanner row (rank group kind tty pid title app elapsed cpu mem ports agent)
# J = a folder record (pid cwd project)
sample() {
  printf 'S\t1\tagent\t-\tttys001\t612\tclaude\tTerminal\t201945\t26.6\t164\t-\tclaude\n'
  printf 'S\t2\tserver\tserver\tttys003\t632\tnpm run dev\tTerminal\t83720\t12.0\t503\t3000,3001\t-\n'
  printf 'S\t2\tserver\tworker\tttys005\t652\tphp artisan queue:work\tTerminal\t15140\t96.0\t1450\t-\t-\n'
  printf 'S\t3\trunning\t-\tttys004\t642\tmake test\tGhostty\t41\t78.0\t20\t-\t-\n'
  printf 'S\t4\tidle\t-\tttys008\t721\tzsh\tVS Code\t18010\t0.0\t1\t-\t-\n'
  printf 'J\t612\t/home/dev/code/termainder\ttermainder\n'
  printf 'J\t632\t/home/dev/code/web client\tweb client\n'
}
# jraw <json> <dotted.path>: parse strictly (macOS's JavaScript engine) and print the value;
# strings are printed bare, everything else as JSON. A parse error exits nonzero.
jraw() {
  osascript -l JavaScript -e 'function run(a){var v=a[1].split(".").reduce(function(x,k){return x[k]},JSON.parse(a[0]));return typeof v==="string"?v:JSON.stringify(v)}' -- "$1" "$2"
}
table() { sample | awk -F'\t' -v fmt=table -f "$RENDER"; }
json()  { sample | awk -F'\t' -v fmt=json -v now=2026-12-16T17:12:00Z -f "$RENDER"; }

@test "the table has a header and one line per session" {
  run table
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | wc -l | tr -d ' ')" -eq 6 ]
  [[ "${lines[0]}" == GROUP*TITLE*PROJECT*APP*TTY*UP*PORT*CPU*MEM ]]
}

@test "table rows show group, title, project, app, tty, uptime, port, CPU and memory" {
  run table
  [[ "${lines[1]}" == agent*claude*termainder*Terminal*ttys001*"2d 8h"*"27%"*164M ]]
  [[ "${lines[2]}" == server*"npm run dev"*"web client"*Terminal*ttys003*23h*3000,3001*"12%"*503M ]]
}

@test "a worker is labelled worker in the table" {
  run table
  [[ "${lines[3]}" == worker*"php artisan queue:work"* ]]
}

@test "a session with no known folder shows a dash for the project" {
  run table
  [[ "${lines[4]}" == running*"make test"*-*Ghostty* ]]
}

@test "uptime reads like the window: 0:41, 14m, 4h 12m, 2d 8h" {
  run bash -c "printf 'S\t3\trunning\t-\tttys1\t1\ta\tTerminal\t41\t0\t1\t-\t-\nS\t3\trunning\t-\tttys2\t2\tb\tTerminal\t840\t0\t1\t-\t-\nS\t3\trunning\t-\tttys3\t3\tc\tTerminal\t15120\t0\t1\t-\t-\nS\t3\trunning\t-\tttys4\t4\td\tTerminal\t201600\t0\t1\t-\t-\n' | awk -F'\t' -v fmt=table -f '$RENDER'"
  [[ "${lines[1]}" == *" 0:41 "* ]]
  [[ "${lines[2]}" == *" 14m "* ]]
  [[ "${lines[3]}" == *" 4h 12m "* ]]
  [[ "${lines[4]}" == *" 2d 8h "* ]]
}

@test "long titles are cut so the columns stay aligned" {
  t="$(printf 'x%.0s' {1..60})"
  run bash -c "printf 'S\t3\trunning\t-\tttys1\t1\t$t\tTerminal\t5\t0\t1\t-\t-\n' | awk -F'\t' -v fmt=table -f '$RENDER'"
  [ "${#lines[1]}" -lt 130 ]
}

@test "an empty scan says so instead of printing an empty table" {
  run bash -c "printf '' | awk -F'\t' -v fmt=table -f '$RENDER'"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Nothing is running in a terminal"* ]]
}

# --- JSON ---------------------------------------------------------------------

@test "the JSON output parses as strict JSON" {
  run jraw "$(json)" schema
  [ "$status" -eq 0 ]
  [ "$output" = 1 ]
}

@test "the JSON has the schema, a timestamp and one object per session" {
  out="$(json)"
  [ "$(jraw "$out" generated_at)" = 2026-12-16T17:12:00Z ]
  [ "$(jraw "$out" sessions.length)" = 5 ]
}

@test "JSON session fields: id, group, title, project, folder, terminal, pid, elapsed, CPU, memory" {
  out="$(json)"
  [ "$(jraw "$out" sessions.0.id)" = ttys001:612 ]
  [ "$(jraw "$out" sessions.0.group)" = agent ]
  [ "$(jraw "$out" sessions.0.title)" = claude ]
  [ "$(jraw "$out" sessions.0.project)" = termainder ]
  [ "$(jraw "$out" sessions.0.cwd)" = /home/dev/code/termainder ]
  [ "$(jraw "$out" sessions.0.terminal.app)" = Terminal ]
  [ "$(jraw "$out" sessions.0.terminal.tty)" = /dev/ttys001 ]
  [ "$(jraw "$out" sessions.0.pid)" = 612 ]
  [ "$(jraw "$out" sessions.0.elapsed_seconds)" = 201945 ]
  [ "$(jraw "$out" sessions.0.cpu_percent)" = 26.6 ]
  [ "$(jraw "$out" sessions.0.memory_mb)" = 164 ]
  [ "$(jraw "$out" sessions.0.agent)" = claude ]
}

@test "JSON lists every listening port as a number, and the kind of server" {
  out="$(json)"
  [ "$(jraw "$out" sessions.1.listening_ports)" = "[3000,3001]" ]
  [ "$(jraw "$out" sessions.1.kind)" = server ]
  [ "$(jraw "$out" sessions.2.kind)" = worker ]
  [ "$(jraw "$out" sessions.2.listening_ports)" = "[]" ]
}

@test "JSON uses null for what is unknown, never an empty string" {
  out="$(json)"
  # session 3 is 'make test': no folder record, no agent, no kind
  [ "$(jraw "$out" sessions.3.project)" = null ]
  [ "$(jraw "$out" sessions.3.cwd)" = null ]
  [ "$(jraw "$out" sessions.3.agent)" = null ]
  [ "$(jraw "$out" sessions.3.kind)" = null ]
}

@test "JSON escapes quotes and backslashes in titles and folders" {
  out="$(printf 'S\t3\trunning\t-\tttys1\t1\ta"b\\c\tTerminal\t5\t0\t1\t-\t-\nJ\t1\t/tmp/a"b\\c\tp"q\n' | awk -F'\t' -v fmt=json -v now=x -f "$RENDER")"
  [ "$(jraw "$out" sessions.0.title)" = 'a"b\c' ]
  [ "$(jraw "$out" sessions.0.project)" = 'p"q' ]
}

@test "an empty scan is valid JSON with no sessions" {
  out="$(printf '' | awk -F'\t' -v fmt=json -v now=x -f "$RENDER")"
  [ "$(jraw "$out" sessions.length)" = 0 ]
}

# --- finished commands (F records from the session store) ----------------------------
# F epoch duration exit tty app project title

finished_sample() {
  printf 'F\t999700\t38\t0\tttys004\tTerminal\tshop-api\tnpm test\n'
  printf 'F\t999400\t72\t101\tttys010\tGhostty\tapi-gateway\tcargo build\n'
}
table_f() { { sample; finished_sample; } | awk -F'\t' -v fmt=table -v now_epoch=1000000 -f "$RENDER"; }
json_f()  { { sample; finished_sample; } | awk -F'\t' -v fmt=json -v now=2026-12-16T17:12:00Z -v now_epoch=1000000 -f "$RENDER"; }

@test "finished commands follow the running ones in the table, marked done or failed" {
  run table_f
  [ "$(printf '%s\n' "$output" | wc -l | tr -d ' ')" -eq 8 ]
  [[ "${lines[6]}" == done*"npm test"*shop-api*Terminal*ttys004*"5m ago"*"ok 38s" ]]
  [[ "${lines[7]}" == failed*"cargo build"*api-gateway*Ghostty*ttys010*"10m ago"*"exit 101 1m 12s" ]]
}

@test "with only finished commands the table still shows them" {
  run bash -c "$(declare -f finished_sample); finished_sample | awk -F'\t' -v fmt=table -v now_epoch=1000000 -f '$RENDER'"
  [[ "${lines[0]}" == GROUP* ]]
  [[ "${lines[1]}" == done*"npm test"* ]]
}

@test "ages read like the window: seconds, minutes, hours" {
  run bash -c "printf 'F\t999990\t1\t0\tt\tA\tp\ta\nF\t996400\t1\t0\tt\tA\tp\tb\nF\t990000\t1\t0\tt\tA\tp\tc\n' | awk -F'\t' -v fmt=table -v now_epoch=1000000 -f '$RENDER'"
  [[ "${lines[1]}" == *"10s ago"* ]]
  [[ "${lines[2]}" == *"1h ago"* ]]
  [[ "${lines[3]}" == *"2h ago"* ]]
}

@test "JSON: a finished command has a result with outcome, exit code, duration and time" {
  out="$(json_f)"
  [ "$(jraw "$out" sessions.length)" = 7 ]
  [ "$(jraw "$out" sessions.5.group)" = finished ]
  [ "$(jraw "$out" sessions.5.title)" = "npm test" ]
  [ "$(jraw "$out" sessions.5.project)" = shop-api ]
  [ "$(jraw "$out" sessions.5.terminal.app)" = Terminal ]
  [ "$(jraw "$out" sessions.5.terminal.tty)" = /dev/ttys004 ]
  [ "$(jraw "$out" sessions.5.result.outcome)" = succeeded ]
  [ "$(jraw "$out" sessions.5.result.exit_code)" = 0 ]
  [ "$(jraw "$out" sessions.5.result.duration_seconds)" = 38 ]
  [ "$(jraw "$out" sessions.5.result.finished_at)" = "$(date -u -r 999700 +%Y-%m-%dT%H:%M:%SZ)" ]
  [ "$(jraw "$out" sessions.6.result.outcome)" = failed ]
  [ "$(jraw "$out" sessions.6.result.exit_code)" = 101 ]
}

@test "JSON: a finished command has no pid, no uptime and no ports; a running one has result null" {
  out="$(json_f)"
  [ "$(jraw "$out" sessions.5.pid)" = null ]
  [ "$(jraw "$out" sessions.5.elapsed_seconds)" = null ]
  [ "$(jraw "$out" sessions.5.listening_ports)" = "[]" ]
  [ "$(jraw "$out" sessions.0.result)" = null ]
}

@test "JSON timestamps are right across a leap day and the epoch itself" {
  out="$(printf 'F\t0\t1\t0\tt\tA\tp\ta\nF\t951782400\t1\t0\tt\tA\tp\tb\nF\t1709164800\t1\t0\tt\tA\tp\tc\nF\t4102444800\t1\t0\tt\tA\tp\td\n' | awk -F'\t' -v fmt=json -v now=x -v now_epoch=4102444900 -f "$RENDER")"
  for i in 0 1 2 3; do
    t=$(printf '0\n951782400\n1709164800\n4102444800\n' | sed -n "$((i + 1))p")
    [ "$(jraw "$out" "sessions.$i.result.finished_at")" = "$(date -u -r "$t" +%Y-%m-%dT%H:%M:%SZ)" ]
  done
}

@test "an unknown tty is null in JSON, not /dev/-" {
  out="$(printf 'F\t999700\t5\t0\t-\t-\t-\tmake\n' | awk -F'\t' -v fmt=json -v now=x -v now_epoch=1000000 -f "$RENDER")"
  [ "$(jraw "$out" sessions.0.terminal.tty)" = null ]
  [ "$(jraw "$out" sessions.0.terminal.app)" = null ]
  [ "$(jraw "$out" sessions.0.project)" = null ]
}
