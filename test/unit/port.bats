#!/usr/bin/env bats
# termainder port: who holds a TCP port. ps and lsof are stubbed; one test uses a real listener.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  TERMAINDER="$ROOT/bin/termainder"
  FIX="$ROOT/test/fixtures/scan"
  export TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/no-config"
  export TERMAINDER_STATE_DIR="$BATS_TEST_TMPDIR/state"
  STUBS="$BATS_TEST_TMPDIR/stubs"; REPOS="$BATS_TEST_TMPDIR/repos"
  mkdir -p "$STUBS" "$REPOS/web client/.git" "$REPOS/scratch"
  sed "s#@REPOS@#$REPOS#" "$FIX/lsof_cwd_template.txt" > "$BATS_TEST_TMPDIR/cwd.txt"
  printf '#!/bin/sh\ncat "%s"\n' "$FIX/ps.txt" > "$STUBS/ps"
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

jraw() {
  osascript -l JavaScript -e 'function run(a){var v=a[1].split(".").reduce(function(x,k){return x[k]},JSON.parse(a[0]));return typeof v==="string"?v:JSON.stringify(v)}' -- "$1" "$2"
}

@test "a port held by a command in a terminal: who, how long, and what started it" {
  run "$TERMAINDER" port 3000
  [ "$status" -eq 0 ]
  [[ "$output" == *"Port 3000 is in use by 1 process."* ]]
  [[ "$output" == *"node next dev"*"pid 633"*"up 23h 15m"*"CPU 12%"*469M* ]]
  [[ "$output" == *"started by npm run dev in ttys003 (Terminal)"* ]]
}

@test "the project comes from the holder's folder, or the starter's when the holder has none" {
  run "$TERMAINDER" port 3000
  [[ "$output" == *"project web client"* ]]
}

@test "a holder that started itself says where it is running" {
  run "$TERMAINDER" port 8000
  [[ "$output" == *python3*"pid 672"* ]]
  [[ "$output" == *"running in ttys007 (Terminal)"* ]]
  [[ "$output" == *"project scratch"* ]]
}

@test "a holder that is not in a terminal says so" {
  run "$TERMAINDER" port 49549
  [ "$status" -eq 0 ]
  [[ "$output" == *"Code Helper (Plugin)"*"pid 710"* ]]
  [[ "$output" == *"not started from a terminal"* ]]
  # a system or GUI process has a working folder too, but it is not a project
  [[ "$output" != *project* ]]
}

@test "a free port says so and exits 1, so scripts can test it" {
  P=$((61000 + RANDOM % 4000))
  nc -z -w1 127.0.0.1 "$P" > /dev/null 2>&1 && skip "port $P happens to be in use on this machine"
  run "$TERMAINDER" port "$P"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Port $P is free."* ]]
}

@test "a listener that is not one of your processes is not reported as free" {
  command -v python3 > /dev/null || skip "python3 is not available"
  P=$((45000 + RANDOM % 15000))
  python3 -c "
import socket, time
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(('127.0.0.1', $P)); s.listen(5); time.sleep(8)" &
  PY=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do nc -z -w1 127.0.0.1 "$P" > /dev/null 2>&1 && break; sleep 0.3; done
  printf '#!/bin/sh\nexit 0\n' > "$STUBS/lsof"        # lsof sees nothing, as it does for a root-owned listener
  run "$TERMAINDER" port "$P"
  kill "$PY" 2> /dev/null; wait "$PY" 2> /dev/null || true
  [ "$status" -eq 0 ]
  [[ "$output" == *"Something is listening on port $P"*"not one of your processes"* ]]
}

@test "port --json describes the holder" {
  out="$("$TERMAINDER" port 3000 --json)"
  [ "$(jraw "$out" schema)" = 1 ]
  [ "$(jraw "$out" port)" = 3000 ]
  [ "$(jraw "$out" in_use)" = true ]
  [ "$(jraw "$out" hidden_holder)" = false ]
  [ "$(jraw "$out" holders.length)" = 1 ]
  [ "$(jraw "$out" holders.0.pid)" = 633 ]
  [ "$(jraw "$out" holders.0.title)" = "node next dev" ]
  [ "$(jraw "$out" holders.0.terminal.app)" = Terminal ]
  [ "$(jraw "$out" holders.0.terminal.tty)" = /dev/ttys003 ]
  [ "$(jraw "$out" holders.0.elapsed_seconds)" = 83719 ]
  [ "$(jraw "$out" holders.0.cpu_percent)" = 11.8 ]
  [ "$(jraw "$out" holders.0.memory_mb)" = 469 ]
  [ "$(jraw "$out" holders.0.project)" = "web client" ]
  [ "$(jraw "$out" holders.0.started_by.pid)" = 632 ]
  [ "$(jraw "$out" holders.0.started_by.title)" = "npm run dev" ]
}

@test "port --json: no terminal and no starter are null, and a free port is in_use false" {
  out="$("$TERMAINDER" port 49549 --json)"
  [ "$(jraw "$out" holders.0.terminal)" = null ]
  [ "$(jraw "$out" holders.0.started_by)" = null ]
  [ "$(jraw "$out" holders.0.project)" = null ]
  [ "$(jraw "$out" holders.0.cwd)" = null ]
  P=$((61000 + RANDOM % 4000))
  nc -z -w1 127.0.0.1 "$P" > /dev/null 2>&1 && skip "port $P is in use here"
  run "$TERMAINDER" port "$P" --json
  [ "$status" -eq 1 ]
  [ "$(jraw "$output" in_use)" = false ]
  [ "$(jraw "$output" holders)" = "[]" ]
}

@test "the option can come before or after the port" {
  [ "$(jraw "$("$TERMAINDER" port --json 3000)" port)" = 3000 ]
}

@test "a missing, non-numeric or out-of-range port exits 2 with usage" {
  for arg in "" abc 0 65536 -1 3000x; do
    run "$TERMAINDER" port $arg
    [ "$status" -eq 2 ] || { echo "port '$arg' gave $status"; return 1; }
    [[ "$output" == *"usage: termainder port"* ]]
  done
}

@test "two ports, or an unknown option, exit 2 with usage" {
  run "$TERMAINDER" port 3000 3001
  [ "$status" -eq 2 ]
  [[ "$output" == *"usage: termainder port"* ]]
  run "$TERMAINDER" port 3000 --bogus
  [ "$status" -eq 2 ]
  [[ "$output" == *"usage: termainder port"* ]]
}

@test "port says so when ps cannot be read" {
  printf '#!/bin/sh\nexit 1\n' > "$STUBS/ps"
  run "$TERMAINDER" port 3000
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not read the process list"* ]]
}

@test "port never prints a full command line, only the safe title" {
  run "$TERMAINDER" port 3000
  [[ "$output" != *"--service"* ]]
  [[ "$output" != *"node_modules"* ]]
}
