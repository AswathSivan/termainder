#!/usr/bin/env bats
# The watcher's step: previous state + what was observed + the clock in; events and new state out.
# Pure text, tested with fixtures.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  AWK="$ROOT/lib/watch.awk"
}

# step <now> <prev-time> [more awk -v options]: reads the observation lines on stdin.
step() {
  local now="$1" prev="$2"; shift 2
  awk -F'\t' -v now="$now" -v prev="$prev" -v threshold=10 -v grace=10 -v gap=60 -v ignore="vim less ssh top" "$@" -f "$AWK"
}

# row <group> <kind> <tty> <pid> <title> <elapsed> <ppid>: one line of a full scan
row() { printf 'R\t2\t%s\t%s\t%s\t%s\t%s\tTerminal\t%s\t0.0\t10\t-\t-\t%s\n' "$1" "$2" "$3" "$4" "$5" "$6" "$7"; }
# tracked <tty> <pid> <ppid> <start> <title> <group> <kind> <state> <gone_since> <last_seen>
tracked() { printf 'T\t%s:%s:%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\tTerminal\t%s\t%s\t%s\n' "$1" "$2" "$4" "$1" "$2" "$3" "$4" "$5" "$6" "$7" "$8" "$9" "${10}"; }

only() { awk -F'\t' -v k="$1" '$1 == k'; }

@test "a long-running command on a full scan starts being tracked" {
  out="$({ printf 'F\n'; row running - ttys003 632 "make build" 100 631; } | step 1000 "")"
  [ "$(printf '%s\n' "$out" | only T)" = "$(tracked ttys003 632 631 900 "make build" running - alive 0 1000)" ]
}

@test "things that are too young, ignored, or idle are not tracked" {
  out="$({ printf 'F\n'; row running - ttys003 632 "make build" 5 631; row running - ttys004 640 "vim notes" 500 631; row idle - ttys005 650 zsh 500 640; } | step 1000 "")"
  [ -z "$(printf '%s\n' "$out" | only T)" ]
}

@test "agents, servers and workers are tracked, with their group and kind" {
  out="$({ printf 'F\n'; row agent - ttys001 612 claude 500 611; row server server ttys003 632 "npm run dev" 500 631; row server worker ttys005 652 "php artisan queue:work" 500 651; } | step 1000 "")"
  [ "$(printf '%s\n' "$out" | only T | wc -l | tr -d ' ')" -eq 3 ]
  printf '%s\n' "$out" | only T | grep -q "claude	agent	-"
  printf '%s\n' "$out" | only T | grep -q "npm run dev	server	server"
  printf '%s\n' "$out" | only T | grep -q "php artisan queue:work	server	worker"
}

@test "the first cycle never notifies, whatever it sees" {
  out="$({ printf 'F\n'; row running - ttys003 632 "make build" 100 631; } | step 1000 "")"
  [ -z "$(printf '%s\n' "$out" | only NOTIFY)" ]
  [ -z "$(printf '%s\n' "$out" | only GROUP)" ]
}

@test "something still alive on a full scan stays tracked and its last-seen time moves on" {
  out="$({ printf 'F\n'; tracked ttys003 632 631 900 "make build" running - alive 0 1000; row running - ttys003 632 "make build" 130 631; } | step 1030 1000)"
  [ "$(printf '%s\n' "$out" | only T)" = "$(tracked ttys003 632 631 900 "make build" running - alive 0 1030)" ]
  [ -z "$(printf '%s\n' "$out" | only NOTIFY)" ]
}

@test "a quiet tick changes nothing but the last-seen time, and asks for no more work" {
  out="$({ tracked ttys003 632 631 900 "make build" running - alive 0 1000; } | step 1002 1000)"
  [ "$(printf '%s\n' "$out" | only T)" = "$(tracked ttys003 632 631 900 "make build" running - alive 0 1002)" ]
  [ "$(printf '%s\n' "$out" | only PENDING)" = "$(printf 'PENDING\t0')" ]
}

@test "when a tracked process dies it becomes pending, with no notification yet" {
  out="$({ tracked ttys003 632 631 900 "make build" running - alive 0 1000; printf 'D\t632\n'; } | step 1002 1000)"
  [ "$(printf '%s\n' "$out" | only T)" = "$(tracked ttys003 632 631 900 "make build" running - pending 1002 1000)" ]
  [ -z "$(printf '%s\n' "$out" | only NOTIFY)" ]
  [ "$(printf '%s\n' "$out" | only PENDING)" = "$(printf 'PENDING\t1')" ]
}

@test "still gone after the grace period: one notification, with how long it ran" {
  out="$({ tracked ttys003 632 631 900 "make build" running - pending 1002 1000; printf 'D\t632\n'; } | step 1013 1011)"
  [ "$(printf '%s\n' "$out" | only NOTIFY)" = "$(printf 'NOTIFY\tdone\tttys003\tmake build\t100')" ]
  [ -z "$(printf '%s\n' "$out" | only T)" ]
}

@test "not yet past the grace period: still pending, nothing sent" {
  out="$({ tracked ttys003 632 631 900 "make build" running - pending 1002 1000; printf 'D\t632\n'; } | step 1011 1009)"
  [ -z "$(printf '%s\n' "$out" | only NOTIFY)" ]
  [ "$(printf '%s\n' "$out" | only T | cut -f11)" = pending ]
}

@test "servers and workers raise attention; agents and plain commands are done" {
  for spec in "agent:-:done" "server:server:attention" "server:worker:attention" "running:-:done"; do
    g="${spec%%:*}"; rest="${spec#*:}"; k="${rest%%:*}"; ev="${rest#*:}"
    out="$({ tracked ttys003 632 631 900 thing "$g" "$k" pending 1002 1000; printf 'D\t632\n'; } | step 1013 1011)"
    [ "$(printf '%s\n' "$out" | only NOTIFY | cut -f2)" = "$ev" ] || { echo "$g/$k gave $(printf '%s\n' "$out" | only NOTIFY)"; return 1; }
  done
}

@test "a server that restarts itself within the grace period is silent" {
  out="$({ printf 'F\n'; tracked ttys003 632 631 900 "npm run dev" server server pending 1002 1000; row server server ttys003 700 "npm run dev" 8 631; } | step 1013 1011)"
  [ -z "$(printf '%s\n' "$out" | only NOTIFY)" ]
  # the old entry is dropped, the new one is tracked once it is old enough
  [ -z "$(printf '%s\n' "$out" | only T | grep ':632:')" ]
}

@test "when the shell it ran in is gone too, the tab was closed, and that is silent" {
  out="$({ tracked ttys003 632 631 900 "make build" running - pending 1002 1000; printf 'D\t632\nD\t631\n'; } | step 1013 1011)"
  [ -z "$(printf '%s\n' "$out" | only NOTIFY)" ]
  [ -z "$(printf '%s\n' "$out" | only T)" ]
}

@test "if the zsh plugin already reported this terminal at that moment, the watcher stays quiet" {
  out="$({ tracked ttys003 632 631 900 "make build" running - pending 1002 1000; printf 'D\t632\n'; printf 'H\tttys003\t1001\n'; } | step 1013 1011)"
  [ -z "$(printf '%s\n' "$out" | only NOTIFY)" ]
}

@test "a record for a different terminal, or from long ago, does not silence it" {
  out="$({ tracked ttys003 632 631 900 "make build" running - pending 1002 1000; printf 'D\t632\n'; printf 'H\tttys009\t1001\nH\tttys003\t500\n'; } | step 1013 1011)"
  [ "$(printf '%s\n' "$out" | only NOTIFY | wc -l | tr -d ' ')" -eq 1 ]
}

@test "after a sleep or a long pause, it relearns quietly instead of reporting what changed meanwhile" {
  out="$({ tracked ttys003 632 631 900 "make build" running - alive 0 1000; tracked ttys004 640 639 900 "npm run dev" server server pending 1002 1000; printf 'D\t632\nD\t640\n'; } | step 5000 1000)"
  [ -z "$(printf '%s\n' "$out" | only NOTIFY)" ]
  [ -z "$(printf '%s\n' "$out" | only GROUP)" ]
  [ -z "$(printf '%s\n' "$out" | only T)" ]
}

@test "a process id reused by something new is not mistaken for the old process" {
  out="$({ printf 'F\n'; tracked ttys003 632 631 900 "make build" running - alive 0 1000; row running - ttys003 632 "other thing" 3 631; } | step 1030 1000)"
  [ "$(printf '%s\n' "$out" | only T | cut -f11)" = pending ]
}

@test "up to three endings in one scan are announced one by one" {
  out="$({ for i in 1 2 3; do tracked ttys00$i 60$i 50$i 900 "job$i" running - pending 1002 1000; printf 'D\t60%s\n' "$i"; done; } | step 1013 1011)"
  [ "$(printf '%s\n' "$out" | only NOTIFY | wc -l | tr -d ' ')" -eq 3 ]
  [ -z "$(printf '%s\n' "$out" | only GROUP)" ]
}

@test "more than three at once is one grouped announcement, never a storm" {
  out="$({ for i in 1 2 3 4 5; do tracked ttys00$i 60$i 50$i 900 "job$i" running - pending 1002 1000; printf 'D\t60%s\n' "$i"; done; } | step 1013 1011)"
  [ -z "$(printf '%s\n' "$out" | only NOTIFY)" ]
  [ "$(printf '%s\n' "$out" | only GROUP | wc -l | tr -d ' ')" -eq 1 ]
  [ "$(printf '%s\n' "$out" | only GROUP | cut -f2-3)" = "$(printf 'done\t5')" ]
  [ "$(printf '%s\n' "$out" | only GROUP | cut -f4)" = "job1, job2, job3 and 2 more" ]
}

@test "a group that includes a server raises attention" {
  out="$({ for i in 1 2 3; do tracked ttys00$i 60$i 50$i 900 "job$i" running - pending 1002 1000; printf 'D\t60%s\n' "$i"; done; tracked ttys009 690 580 900 web server server pending 1002 1000; printf 'D\t690\n'; } | step 1013 1011)"
  [ "$(printf '%s\n' "$out" | only GROUP | cut -f2)" = attention ]
}

@test "no more than five announcements a minute: the rest are dropped" {
  out="$({ for t in 960 970 980 990 1000; do printf 'N\t%s\n' "$t"; done; tracked ttys003 632 631 900 "make build" running - pending 1002 1000; printf 'D\t632\n'; } | step 1013 1011)"
  [ -z "$(printf '%s\n' "$out" | only NOTIFY)" ]
  [ "$(printf '%s\n' "$out" | only SUPPRESSED)" = "$(printf 'SUPPRESSED\t1')" ]
}

@test "announcements older than a minute no longer count against the limit" {
  out="$({ for t in 900 910 920 930 940; do printf 'N\t%s\n' "$t"; done; tracked ttys003 632 631 900 "make build" running - pending 1002 1000; printf 'D\t632\n'; } | step 1013 1011)"
  [ "$(printf '%s\n' "$out" | only NOTIFY | wc -l | tr -d ' ')" -eq 1 ]
  # old entries are forgotten, the new one is remembered
  [ "$(printf '%s\n' "$out" | only N)" = "$(printf 'N\t1013')" ]
}

@test "the pids to watch cheaply are the tracked processes and their shells" {
  out="$({ printf 'F\n'; row running - ttys003 632 "make build" 100 631; row agent - ttys001 612 claude 500 611; } | step 1000 "")"
  [ "$(printf '%s\n' "$out" | only PIDS)" = "$(printf 'PIDS\t611 612 631 632')" ]
}

@test "the tracked set has a ceiling" {
  out="$({ printf 'F\n'; for i in $(seq 1 250); do row running - "ttys$i" "$((1000 + i))" "job$i" 100 1; done; } | step 1000 "" | only T | wc -l | tr -d ' ')"
  [ "$out" -le 200 ]
}

@test "exactly at the grace period it is announced" {
  out="$({ tracked ttys003 632 631 900 "make build" running - pending 1002 1000; printf 'D\t632\n'; } | step 1012 1010)"
  [ "$(printf '%s\n' "$out" | only NOTIFY | wc -l | tr -d ' ')" -eq 1 ]
}

@test "a different server in the same terminal, or the same server in another terminal, is not a restart" {
  out="$({ printf 'F\n'; tracked ttys003 632 631 900 "npm run dev" server server pending 1002 1000; row server server ttys003 700 "php artisan serve" 8 631; } | step 1013 1011)"
  [ "$(printf '%s\n' "$out" | only NOTIFY | wc -l | tr -d ' ')" -eq 1 ]
  out="$({ printf 'F\n'; tracked ttys003 632 631 900 "npm run dev" server server pending 1002 1000; row server server ttys004 700 "npm run dev" 8 631; } | step 1013 1011)"
  [ "$(printf '%s\n' "$out" | only NOTIFY | wc -l | tr -d ' ')" -eq 1 ]
}
