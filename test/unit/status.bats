#!/usr/bin/env bats
# termainder status: the whole pipeline, with stubbed ps and lsof.

setup() {
  export TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/no-config"  # never read a real config file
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
