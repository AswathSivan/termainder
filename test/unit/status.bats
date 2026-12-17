#!/usr/bin/env bats
# termainder status: the whole pipeline, with stubbed ps and lsof.

setup() {
  export TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/no-config"  # never read a real config file
  export TERMAINDER_STATE_DIR="$BATS_TEST_TMPDIR/state"  # never touch the real history
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  TERMAINDER="$ROOT/bin/termainder"
  FIX="$ROOT/test/fixtures/scan"
  STUBS="$BATS_TEST_TMPDIR/stubs"
  REPOS="$BATS_TEST_TMPDIR/repos"
  mkdir -p "$STUBS" "$REPOS/termainder/.git" "$REPOS/termainder/lib" "$REPOS/web client/.git" "$REPOS/api/.git" "$REPOS/scratch"
  sed "s#@REPOS@#$REPOS#" "$FIX/lsof_cwd_template.txt" > "$BATS_TEST_TMPDIR/cwd.txt"
  cat > "$STUBS/ps" <<STUB
#!/bin/sh
cat "$FIX/ps.txt"
STUB
  cat > "$STUBS/lsof" <<STUB
#!/bin/sh
case "\$*" in
  *cwd*) cat "$BATS_TEST_TMPDIR/cwd.txt" ;;
  *) cat "$FIX/lsof_ports.txt" ;;
esac
STUB
  chmod +x "$STUBS"/*
  PATH="$STUBS:$PATH"
}

# jraw <json> <dotted.path>: strict parse, print the value (strings bare).
jraw() {
  osascript -l JavaScript -e 'function run(a){var v=a[1].split(".").reduce(function(x,k){return x[k]},JSON.parse(a[0]));return typeof v==="string"?v:JSON.stringify(v)}' -- "$1" "$2"
}

@test "status prints a header and one line per session, most important first" {
  run "$TERMAINDER" status
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | wc -l | tr -d ' ')" -eq 11 ]
  [[ "${lines[0]}" == GROUP*TITLE*PROJECT* ]]
  [[ "${lines[1]}" == agent*claude* ]]
  [[ "${lines[10]}" == idle* ]]
}

@test "status shows the project: the repository name, or the folder name outside a repository" {
  run "$TERMAINDER" status
  [[ "$output" == *"npm run dev"*"web client"* ]]
  [[ "$output" == *"make test"*api* ]]
  [[ "$output" == *"claude"*termainder* ]]
  [[ "$output" == *zsh*scratch* ]]
}

@test "status shows servers with their ports and workers with their kind" {
  run "$TERMAINDER" status
  [[ "$output" == *server*"npm run dev"*3000* ]]
  [[ "$output" == *worker*"php artisan queue:work"* ]]
}

@test "status --json is valid JSON with one object per session" {
  out="$("$TERMAINDER" status --json)"
  [ "$(jraw "$out" schema)" = 1 ]
  [ "$(jraw "$out" sessions.length)" = 10 ]
  [ "$(jraw "$out" sessions.0.group)" = agent ]
  [ "$(jraw "$out" sessions.0.project)" = termainder ]
  [ "$(jraw "$out" sessions.0.cwd)" = "$REPOS/termainder/lib" ]
}

@test "status --json never contains a full command line, only the safe title" {
  out="$("$TERMAINDER" status --json)"
  [[ "$out" != *"--queue=emails"* ]]
  [[ "$out" != *"--service=0.19.0"* ]]
  [[ "$out" != *"--tries=3"* ]]
}

@test "status with an unknown option exits 2 with usage" {
  run "$TERMAINDER" status --bogus
  [ "$status" -eq 2 ]
  [[ "$output" == *"usage: termainder status"* ]]
}

@test "status still works when lsof finds nothing (it exits 1)" {
  printf '#!/bin/sh\nexit 1\n' > "$STUBS/lsof"
  run "$TERMAINDER" status
  [ "$status" -eq 0 ]
  # without port data the dev server is just a running command
  [[ "$output" == *running*"npm run dev"* ]]
}

@test "status says so when ps cannot be read" {
  printf '#!/bin/sh\nexit 1\n' > "$STUBS/ps"
  run "$TERMAINDER" status
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not read the process list"* ]]
}

@test "status with nothing running says so" {
  printf '#!/bin/sh\nexit 0\n' > "$STUBS/ps"
  run "$TERMAINDER" status
  [ "$status" -eq 0 ]
  [[ "$output" == *"Nothing is running in a terminal"* ]]
}

@test "TERMAINDER_WORKERS makes a matching background job show up as a worker" {
  run "$TERMAINDER" status
  [[ "$output" != *"sleep 300"* ]]
  TERMAINDER_WORKERS=sleep run "$TERMAINDER" status
  [[ "$output" == *worker*"sleep 300"* ]]
}

@test "the config file can add workers and agents too" {
  printf 'TERMAINDER_WORKERS=sleep\n' > "$BATS_TEST_TMPDIR/cfg"; chmod 600 "$BATS_TEST_TMPDIR/cfg"
  TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/cfg" run "$TERMAINDER" status
  [[ "$output" == *worker*"sleep 300"* ]]
}

# --- finished commands from the session store ------------------------------------------

record() {  # record <seconds ago> <duration> <exit> <title>
  mkdir -p "$TERMAINDER_STATE_DIR"
  printf '%s\t%s\t%s\tttys004\tTerminal\tshop-api\t%s\n' "$(( $(date +%s) - $1 ))" "$2" "$3" "$4" >> "$TERMAINDER_STATE_DIR/history"
}

@test "status shows finished commands after what is running" {
  record 300 38 0 "npm test"
  record 120 72 101 "cargo build"
  run "$TERMAINDER" status
  [[ "$output" == *done*"npm test"*"5m ago"* ]]
  [[ "$output" == *failed*"cargo build"*"2m ago"*"exit 101"* ]]
  # newest first, and after the running rows
  [ "$(printf '%s\n' "$output" | grep -n 'cargo build' | cut -d: -f1)" -lt "$(printf '%s\n' "$output" | grep -n 'npm test' | cut -d: -f1)" ]
  [ "$(printf '%s\n' "$output" | grep -n 'claude' | cut -d: -f1)" -lt "$(printf '%s\n' "$output" | grep -n 'cargo build' | cut -d: -f1)" ]
}

@test "status --json includes finished commands with a result" {
  record 300 38 0 "npm test"
  record 120 72 101 "cargo build"
  out="$("$TERMAINDER" status --json)"
  [ "$(jraw "$out" sessions.length)" = 12 ]
  [ "$(jraw "$out" sessions.10.title)" = "cargo build" ]
  [ "$(jraw "$out" sessions.10.result.outcome)" = failed ]
  [ "$(jraw "$out" sessions.10.result.exit_code)" = 101 ]
  [ "$(jraw "$out" sessions.11.result.outcome)" = succeeded ]
}

@test "status leaves out finished commands older than 24 hours" {
  record 90000 5 0 "ancient job"
  record 300 5 0 "recent job"
  run "$TERMAINDER" status
  [[ "$output" != *"ancient job"* ]]
  [[ "$output" == *"recent job"* ]]
}

@test "status shows at most 50 finished commands" {
  for i in $(seq 1 60); do record $((100 + i)) 5 0 "job$i"; done
  out="$("$TERMAINDER" status --json)"
  [ "$(jraw "$out" sessions.length)" = 60 ]
}

@test "TERMAINDER_HISTORY=0 hides the history from status as well" {
  record 300 38 0 "npm test"
  TERMAINDER_HISTORY=0 run "$TERMAINDER" status
  [[ "$output" != *"npm test"* ]]
}

@test "status works with no history file at all" {
  run "$TERMAINDER" status
  [ "$status" -eq 0 ]
  [[ "$output" != *"done"* ]]
}
