#!/usr/bin/env bats
# termainder watch: the loop around watch.awk. ps, lsof and osascript are stubbed.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  TERMAINDER="$ROOT/bin/termainder"
  export TERMAINDER_CONFIG="$BATS_TEST_TMPDIR/no-config"
  export TERMAINDER_STATE_DIR="$BATS_TEST_TMPDIR/state"
  export _TERMAINDER_WATCH_GRACE=0
  STUBS="$BATS_TEST_TMPDIR/stubs"; SEQ="$BATS_TEST_TMPDIR/seq"; LOG="$BATS_TEST_TMPDIR/osascript.log"
  mkdir -p "$STUBS" "$SEQ"; : > "$LOG"
  # ps: each call prints the next file ps.1, ps.2 ...; the last one repeats
  cat > "$STUBS/ps" <<STUB
#!/bin/sh
[ "\$1" = -p ] && exec /bin/ps "\$@"
n=\$(cat "$SEQ/n" 2>/dev/null || echo 0); n=\$((n + 1)); echo \$n > "$SEQ/n"
f="$SEQ/ps.\$n"; [ -f "\$f" ] || f="\$(ls "$SEQ"/ps.* | sort | tail -1)"
cat "\$f"
STUB
  printf '#!/bin/sh\ncase "$*" in *cwd*) ;; *) printf "p%s\\nn*:3000\\n" 641 ;; esac\n' > "$STUBS/lsof"
  printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s"\n' "$LOG" > "$STUBS/osascript"
  chmod +x "$STUBS"/*
  PATH="$STUBS:$PATH"
  # a live process to play the shell, and a pid that is certainly gone
  sleep 60 & SHELLPID=$!
  DEAD=$((90000 + RANDOM % 9000)); while kill -0 "$DEAD" 2> /dev/null; do DEAD=$((DEAD + 1)); done
}

teardown() { kill "$SHELLPID" 2> /dev/null || true; }

# a ps listing: Terminal, the shell, and optionally a dev server started from it
listing() {
  local shell="$1" server="$2"
  printf '  600     1   600     0 ??       Ss   10-02:00:00   1.2  90000 /System/Applications/Utilities/Terminal.app/Contents/MacOS/Terminal\n'
  printf '  630   600   630   630 ttys003  Ss      23:15:21   0.0   4160 login -pf dev\n'
  if [ "$server" = yes ]; then
    printf ' %s   630  %s   640 ttys003  Ss      23:15:20   0.0    544 -zsh\n' "$shell" "$shell"
    printf '  640 %s   640   640 ttys003  S+         05:00   0.1   9000 npm run dev\n' "$shell"
    printf '  641   640   640   640 ttys003  S+         04:59   9.0  50000 node server.js\n'
  else
    printf ' %s   630  %s  %s ttys003  Ss+     23:15:20   0.0    544 -zsh\n' "$shell" "$shell" "$shell"
  fi
}

shown() { grep -c 'display notification' "$LOG" || true; }

@test "a server that stops while its shell lives is announced once" {
  listing "$SHELLPID" yes > "$SEQ/ps.1"
  listing "$SHELLPID" no  > "$SEQ/ps.2"
  # pid 640 is not alive on this machine, so the first quiet tick sees it gone
  run "$TERMAINDER" watch --interval 0 --cycles 3
  [ "$status" -eq 0 ]
  [ "$(shown)" -eq 1 ]
  grep -q 'npm run dev' "$LOG"
  grep -q 'Stopped' "$LOG"
}

@test "when the shell is gone too, the tab was closed and nothing is announced" {
  listing "$DEAD" yes > "$SEQ/ps.1"
  listing "$DEAD" no  > "$SEQ/ps.2"
  run "$TERMAINDER" watch --interval 0 --cycles 3
  [ "$status" -eq 0 ]
  [ "$(shown)" -eq 0 ]
}

@test "the first cycle only learns: a server already stopped before the watcher saw it is not announced" {
  listing "$SHELLPID" no > "$SEQ/ps.1"
  run "$TERMAINDER" watch --interval 0 --cycles 2
  [ "$(shown)" -eq 0 ]
}

@test "the text of a banner never contains a flag value" {
  sed 's/npm run dev/npm run dev --token=abc123SECRET/' "$SEQ/ps.1" > /dev/null 2>&1 || true
  listing "$SHELLPID" yes | sed 's#npm run dev#npm run dev --token=abc123SECRET#' > "$SEQ/ps.1"
  listing "$SHELLPID" no > "$SEQ/ps.2"
  run "$TERMAINDER" watch --interval 0 --cycles 3
  [ "$(shown)" -eq 1 ]
  ! grep -q 'abc123SECRET' "$LOG"
}

@test "only one watcher runs at a time" {
  mkdir -p "$TERMAINDER_STATE_DIR/watch.lock"
  printf '#!/bin/sh\nwhile :; do sleep 1; done\n' > "$BATS_TEST_TMPDIR/termainder-hold"; chmod +x "$BATS_TEST_TMPDIR/termainder-hold"
  "$BATS_TEST_TMPDIR/termainder-hold" > /dev/null 2>&1 & HOLD=$!
  sleep 0.3                                        # let the script start, so ps shows its name
  echo "$HOLD" > "$TERMAINDER_STATE_DIR/watch.lock/pid"
  run "$TERMAINDER" watch --interval 0 --cycles 1
  kill "$HOLD" 2> /dev/null || true
  [ "$status" -eq 1 ]
  [[ "$output" == *"already running (pid $HOLD)"* ]]
}

@test "a lock left by a crashed watcher is taken over" {
  mkdir -p "$TERMAINDER_STATE_DIR/watch.lock"
  echo "$DEAD" > "$TERMAINDER_STATE_DIR/watch.lock/pid"
  run "$TERMAINDER" watch --interval 0 --cycles 1
  [ "$status" -eq 0 ]
}

@test "a lock whose pid now belongs to an unrelated program is taken over" {
  mkdir -p "$TERMAINDER_STATE_DIR/watch.lock"
  echo "$SHELLPID" > "$TERMAINDER_STATE_DIR/watch.lock/pid"
  run "$TERMAINDER" watch --interval 0 --cycles 1
  [ "$status" -eq 0 ]
}

@test "the lock is removed when the watcher ends, and its folder is private" {
  run "$TERMAINDER" watch --interval 0 --cycles 1
  [ ! -e "$TERMAINDER_STATE_DIR/watch.lock" ]
  [ "$(stat -f %Lp "$TERMAINDER_STATE_DIR")" = 700 ]
}

@test "SIGTERM stops it cleanly and releases the lock" {
  listing "$SHELLPID" no > "$SEQ/ps.1"
  "$TERMAINDER" watch --interval 1 > /dev/null 2>&1 & W=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do [ -d "$TERMAINDER_STATE_DIR/watch.lock" ] && break; sleep 0.3; done
  kill -TERM "$W"
  wait "$W"; code=$?
  [ "$code" -eq 0 ]
  [ ! -e "$TERMAINDER_STATE_DIR/watch.lock" ]
}

@test "bad options exit 2 with usage" {
  for args in "--bogus" "--interval" "--interval x" "--cycles -1" "extra"; do
    run "$TERMAINDER" watch $args
    [ "$status" -eq 2 ] || { echo "'$args' gave $status"; return 1; }
    [[ "$output" == *"usage: termainder watch"* ]]
  done
}
