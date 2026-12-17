#!/usr/bin/env bats
# termainder stop: end one tracked process safely. ps and lsof are stubbed for the scan;
# the processes that get signalled are real, so the tests prove who actually receives what.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  TERMAINDER="$ROOT/bin/termainder"
  export TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/no-config"
  export TERMAINDER_STATE_DIR="$BATS_TEST_TMPDIR/state"
  export _TERMAINDER_STOP_WAIT=1
  STUBS="$BATS_TEST_TMPDIR/stubs"; F="$BATS_TEST_TMPDIR/flags"; MARK="$BATS_TEST_TMPDIR/marker"
  mkdir -p "$STUBS" "$F"
  cat > "$STUBS/ps" <<STUB
#!/bin/sh
case "\$*" in *lstart*) [ -f "$F/flip" ] && { n=\$(cat "$F/c" 2>/dev/null || echo 0); n=\$((n + 1)); echo \$n > "$F/c"; echo "Mon Jan  1 00:00:\$n 2026"; exit 0; } ;; esac
case "\$*" in *lstart*) [ -f "$F/gone" ] && exit 0 ;; esac
case "\$*" in *uid=*) [ -f "$F/root" ] && { echo 0; exit 0; } ;; esac
case "\$1" in -p|-o) exec /bin/ps "\$@" ;; esac
cat "$F/listing"
STUB
  printf '#!/bin/sh\ncase "$*" in *cwd*) ;; *) [ -f "%s/victim" ] && printf "p%%s\\nn*:3000\\n" "$(cat "%s/victim")" ;; esac\nexit 0\n' "$F" "$F" > "$STUBS/lsof"
  chmod +x "$STUBS"/*
  PATH="$STUBS:$PATH"
  command -v python3 > /dev/null || skip "python3 is not available"
  sleep 120 & SHELLPID=$!
  VICTIMS=""
}

teardown() { kill -KILL "$SHELLPID" $VICTIMS 2> /dev/null || true; }   # some victims ignore TERM on purpose

# victim <int|term|both>: a real process in its own group that exits on SIGINT, SIGTERM, or neither when
# the mode says to ignore them. It records which signal it got in $MARK. Sets VICTIM.
victim() {
  python3 - "$1" "$MARK" > /dev/null 2>&1 <<'PY' &
import os, signal, sys, time
mode, mark = sys.argv[1], sys.argv[2]
os.setpgrp()
def note(name):
    open(mark, "a").write(name + "\n")
def on_int(*_):
    note("INT")
    if mode != "ignore-int": sys.exit(0)
def on_term(*_):
    note("TERM")
    if mode not in ("ignore-int", "ignore-both"): sys.exit(0)
signal.signal(signal.SIGINT, on_int); signal.signal(signal.SIGTERM, on_term)
time.sleep(120)
PY
  VICTIM=$!; VICTIMS="$VICTIMS $VICTIM"
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do [ "$(/bin/ps -o pgid= -p "$VICTIM" | tr -d ' ')" = "$VICTIM" ] && break; sleep 0.1; done
  echo "$VICTIM" > "$F/victim"
}

alive() { kill -0 "$1" 2> /dev/null; }

# listing <pid> <title>: Terminal, a login, the shell, and the pid as a foreground command in it
listing() {
  printf '  600     1   600     0 ??       Ss   10-02:00:00   1.2  90000 /System/Applications/Utilities/Terminal.app/Contents/MacOS/Terminal\n'
  printf '  630   600   630   630 ttys003  Ss      23:15:21   0.0   4160 login -pf dev\n'
  printf ' %s   630  %s   %s ttys003  Ss      23:15:20   0.0    544 -zsh\n' "$SHELLPID" "$SHELLPID" "$1"
  printf ' %s %s %s %s ttys003  S+         05:00   0.1   9000 %s\n' "$1" "$SHELLPID" "$1" "$1" "$2"
}

@test "it stops a tracked server with Ctrl-C and says so" {
  victim ignore-nothing
  listing "$VICTIM" "npm run dev" > "$F/listing"
  run "$TERMAINDER" stop --yes "$VICTIM"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Stopped npm run dev"* ]]
  ! alive "$VICTIM"
  [ "$(cat "$MARK")" = INT ]
}

@test "when the process ignores Ctrl-C it is left running and the user is told how to go further" {
  victim ignore-int
  listing "$VICTIM" "npm run dev" > "$F/listing"
  run "$TERMAINDER" stop --yes "$VICTIM"
  [ "$status" -eq 1 ]
  alive "$VICTIM"
  [[ "$output" == *"--force"* ]]
  ! grep -q TERM "$MARK"
}

@test "--force asks politely first (TERM), and only then insists" {
  victim ignore-nothing
  listing "$VICTIM" "npm run dev" > "$F/listing"
  run "$TERMAINDER" stop --yes --force "$VICTIM"
  [ "$status" -eq 0 ]
  ! alive "$VICTIM"
  [ "$(cat "$MARK")" = TERM ]
}

@test "--force ends a process that ignores both Ctrl-C and TERM" {
  victim ignore-both
  listing "$VICTIM" "npm run dev" > "$F/listing"
  run "$TERMAINDER" stop --yes --force "$VICTIM"
  [ "$status" -eq 0 ]
  sleep 0.5; ! alive "$VICTIM"
}

@test "a process termainder does not track is refused and left alone" {
  victim ignore-nothing
  listing "$VICTIM" "npm run dev" > "$F/listing"
  run "$TERMAINDER" stop --yes "$SHELLPID"
  [ "$status" -eq 1 ]
  [[ "$output" == *"not something termainder tracks"* ]]
  alive "$SHELLPID"; alive "$VICTIM"
}

@test "a pid that is not in the scan at all is refused" {
  listing 98 x > "$F/listing"
  run "$TERMAINDER" stop --yes 99999
  [ "$status" -eq 1 ]
  [[ "$output" == *"not something termainder tracks"* ]]
}

@test "an idle shell is refused" {
  printf '  600     1   600     0 ??       Ss   10-02:00:00   1.2  90000 /System/Applications/Utilities/Terminal.app/Contents/MacOS/Terminal\n  630   600   630   630 ttys003  Ss      23:15:21   0.0   4160 login -pf dev\n %s   630  %s  %s ttys003  Ss+     23:15:20   0.0    544 -zsh\n' "$SHELLPID" "$SHELLPID" "$SHELLPID" > "$F/listing"
  run "$TERMAINDER" stop --yes "$SHELLPID"
  [ "$status" -eq 1 ]
  [[ "$output" == *"idle shell"* ]]
  alive "$SHELLPID"
}

@test "pid 0, 1 and negative numbers are refused or rejected" {
  run "$TERMAINDER" stop --yes 1;  [ "$status" -eq 1 ]; [[ "$output" == *"refusing pid 1"* ]]
  run "$TERMAINDER" stop --yes 0;  [ "$status" -eq 1 ]; [[ "$output" == *"refusing pid 0"* ]]
  run "$TERMAINDER" stop --yes -5; [ "$status" -eq 2 ]
}

@test "it refuses to stop itself or the shell it is running in" {
  # the wrapper stands in for the shell: it is termainder's parent
  printf '%s\n' "x" > "$F/listing"
  run bash -c "echo \$\$ > '$F/wrapper'; '$TERMAINDER' stop --yes \$\$; echo rc=\$?"
  [[ "$output" == *"rc=1"* ]]
  [[ "$output" == *"the shell or terminal"* ]]
}

@test "a process that is not the leader of its own group is refused, since a group signal would hit others" {
  sleep 120 & OTHER=$!; VICTIMS="$VICTIMS $OTHER"
  echo "$OTHER" > "$F/victim"
  listing "$OTHER" "npm run dev" > "$F/listing"
  run "$TERMAINDER" stop --yes "$OTHER"
  [ "$status" -eq 1 ]
  [[ "$output" == *"own process group"* ]]
  alive "$OTHER"
}

@test "a process that belongs to someone else is refused" {
  victim ignore-nothing
  listing "$VICTIM" "npm run dev" > "$F/listing"
  touch "$F/root"
  run "$TERMAINDER" stop --yes "$VICTIM"
  [ "$status" -eq 1 ]
  [[ "$output" == *"not yours"* ]]
  alive "$VICTIM"
}

@test "if the process changes between the check and the signal, nothing is sent" {
  victim ignore-nothing
  listing "$VICTIM" "npm run dev" > "$F/listing"
  touch "$F/flip"
  run "$TERMAINDER" stop --yes "$VICTIM"
  [ "$status" -eq 1 ]
  [[ "$output" == *"changed"* ]]
  alive "$VICTIM"
}

@test "a process that vanished after the scan is reported, not claimed as stopped" {
  victim ignore-nothing
  listing "$VICTIM" "npm run dev" > "$F/listing"
  touch "$F/gone"
  run "$TERMAINDER" stop --yes "$VICTIM"
  [ "$status" -eq 1 ]
  [[ "$output" == *"already gone"* ]]
  alive "$VICTIM"
}

@test "without --yes and with nobody to answer, it refuses instead of guessing" {
  victim ignore-nothing
  listing "$VICTIM" "npm run dev" > "$F/listing"
  run "$TERMAINDER" stop "$VICTIM" < /dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"--yes"* ]]
  alive "$VICTIM"
}

@test "asked at a keyboard: no leaves it running, yes stops it" {
  command -v script > /dev/null || skip "script is not available"
  victim ignore-nothing
  listing "$VICTIM" "npm run dev" > "$F/listing"
  run bash -c "(printf 'n\n'; sleep 3) | script -q /dev/null '$TERMAINDER' stop '$VICTIM'"
  [[ "$output" == *"Stop npm run dev"* ]]
  alive "$VICTIM"
  run bash -c "(printf 'y\n'; sleep 3) | script -q /dev/null '$TERMAINDER' stop '$VICTIM'"
  [[ "$output" == *"Stopped npm run dev"* ]]
  sleep 0.3; ! alive "$VICTIM"
}

@test "bad usage exits 2" {
  for args in "" "abc" "1 2" "--bogus 5" "--yes"; do
    run "$TERMAINDER" stop $args
    [ "$status" -eq 2 ] || { echo "'$args' gave $status"; return 1; }
    [[ "$output" == *"usage: termainder stop"* ]]
  done
}
