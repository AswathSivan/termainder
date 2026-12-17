#!/usr/bin/env bats
# The session store: a private, bounded file of finished commands.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  LIB="$ROOT/lib"
  # shellcheck source=lib/scan.zsh
  source "$LIB/scan.zsh"
  # shellcheck source=lib/redact.zsh
  source "$LIB/redact.zsh"
  # shellcheck source=lib/history.zsh
  source "$LIB/history.zsh"
  export TERMAINDER_STATE_DIR="$BATS_TEST_TMPDIR/state"
  unset TERMAINDER_HISTORY TERM_PROGRAM TTY
  FILE="$TERMAINDER_STATE_DIR/history"
}

mode() { stat -f %Lp "$1"; }

@test "the state folder defaults to ~/Library/Application Support/termainder" {
  unset TERMAINDER_STATE_DIR
  HOME=/h run history_dir
  [ "$output" = "/h/Library/Application Support/termainder" ]
}

@test "recording creates a private folder (0700) and a private file (0600)" {
  history_record "$LIB" 1000000 12 0 "make build"
  [ "$(mode "$TERMAINDER_STATE_DIR")" = 700 ]
  [ "$(mode "$FILE")" = 600 ]
}

@test "a record is one line with seven fields: time, duration, exit code, tty, app, project, title" {
  cd "$BATS_TEST_TMPDIR" && mkdir -p proj/.git && cd proj
  TERM_PROGRAM=vscode TTY=/dev/ttys004 history_record "$LIB" 1000000 12 3 "cargo build --release"
  [ "$(wc -l < "$FILE" | tr -d ' ')" -eq 1 ]
  [ "$(cat "$FILE")" = "$(printf '1000000\t12\t3\tttys004\tVS Code\tproj\tcargo build')" ]
}

@test "unknown or missing context is stored as a dash" {
  cd "$BATS_TEST_TMPDIR" && mkdir -p plain && cd plain
  history_record "$LIB" 1000000 5 0 "make test"
  awk -F'\t' '{ print $4 "|" $5 }' "$FILE" | grep -qx -- '-|-'
}

@test "only the title is stored: flags and values never reach the disk" {
  history_record "$LIB" 1000000 5 0 'curl -H "Authorization: Bearer abc123SECRET" -u bob:hunter2 https://u:pw@example.com'
  [ "$(awk -F'\t' '{print $7}' "$FILE")" = curl ]
  ! grep -q 'SECRET' "$FILE"
  ! grep -q 'hunter2' "$FILE"
}

@test "KNOWN LIMIT: a secret typed as a bare word after the program is kept in the title" {
  # The title is the program plus up to two plain words, and no rule can tell a password
  # from a sub-command. This test records the limit (see SECURITY.md); if it improves, change it.
  history_record "$LIB" 1000000 5 0 'mycli login hunter2'
  [ "$(awk -F'\t' '{print $7}' "$FILE")" = "mycli login hunter2" ]
}

@test "the title is redacted too, in case a token is typed as a plain word" {
  tok="ghp_$(printf 'a%.0s' {1..36})"
  history_record "$LIB" 1000000 5 0 "echo $tok"
  ! grep -q "$tok" "$FILE"
  [ "$(awk -F'\t' '{print $7}' "$FILE")" = "echo [redacted]" ]
}

@test "a multi-line or tab-separated command still makes exactly one line" {
  history_record "$LIB" 1000000 5 0 "$(printf 'make\tbuild\nrm -rf x')"
  [ "$(wc -l < "$FILE" | tr -d ' ')" -eq 1 ]
  [ "$(awk -F'\t' '{print NF}' "$FILE")" -eq 7 ]
}

@test "TERMAINDER_HISTORY=0 records nothing and creates nothing" {
  TERMAINDER_HISTORY=0 history_record "$LIB" 1000000 12 0 "make build"
  [ ! -e "$TERMAINDER_STATE_DIR" ]
}

@test "bad numbers or an empty command record nothing" {
  history_record "$LIB" notanumber 12 0 "make build"
  history_record "$LIB" 1000000 12x 0 "make build"
  history_record "$LIB" 1000000 12 -1 "make build"
  history_record "$LIB" 1000000 12 0 ""
  [ ! -e "$FILE" ]
}

@test "an existing folder or file that is too open is tightened" {
  mkdir -p "$TERMAINDER_STATE_DIR"; chmod 755 "$TERMAINDER_STATE_DIR"
  : > "$FILE"; chmod 644 "$FILE"
  history_record "$LIB" 1000000 12 0 "make build"
  [ "$(mode "$TERMAINDER_STATE_DIR")" = 700 ]
  [ "$(mode "$FILE")" = 600 ]
}

@test "recording never fails the caller, even when the folder cannot be created" {
  TERMAINDER_STATE_DIR=/dev/null/nope run history_record "$LIB" 1000000 12 0 "make build"
  [ "$status" -eq 0 ]
}

@test "the file stays bounded: it is trimmed to the newest 100 lines and stays private" {
  for i in $(seq 1 130); do history_record "$LIB" $((1000000 + i)) 5 0 "task$i"; done
  n="$(wc -l < "$FILE" | tr -d ' ')"
  [ "$n" -le 100 ]
  [ "$n" -ge 50 ]
  grep -q "task130" "$FILE"
  ! grep -q "task1	" "$FILE"
  [ "$(mode "$FILE")" = 600 ]
}

@test "shells recording at the same time lose nothing" {
  for i in $(seq 1 20); do history_record "$LIB" $((1000000 + i)) 5 0 "job$i" & done
  wait
  [ "$(wc -l < "$FILE" | tr -d ' ')" -eq 20 ]
}

# --- reading -----------------------------------------------------------------------

put() { mkdir -p "$TERMAINDER_STATE_DIR"; printf '%b\n' "$@" >> "$FILE"; }

@test "history_read: newest first" {
  put '1000100\t5\t0\tttys1\tTerminal\tp\ta' '1000200\t5\t0\tttys1\tTerminal\tp\tb' '1000300\t5\t0\tttys1\tTerminal\tp\tc'
  run history_read 1000400
  [ "$(printf '%s\n' "$output" | awk -F'\t' '{printf "%s", $7}')" = cba ]
}

@test "history_read: nothing older than 24 hours" {
  put '900000\t5\t0\tttys1\tTerminal\tp\told' '1000000\t5\t0\tttys1\tTerminal\tp\tnew'
  run history_read 1000100
  [ "$output" = "$(printf '1000000\t5\t0\tttys1\tTerminal\tp\tnew')" ]
}

@test "history_read: at most 50 entries" {
  for i in $(seq 1 70); do put "$((1000000 + i))\t5\t0\tttys1\tTerminal\tp\tt$i"; done
  [ "$(history_read 1001000 | wc -l | tr -d ' ')" -eq 50 ]
  history_read 1001000 | head -1 | grep -q 't70$'
}

@test "history_read: malformed lines are ignored" {
  put 'garbage' '1000000\tnotanumber\t0\tt\tA\tp\tx' '1000000\t5\t0\tttys1\tTerminal\tp' '1000000\t5\t0\tttys1\tTerminal\tp\tok'
  run history_read 1000100
  [ "$(printf '%s\n' "$output" | wc -l | tr -d ' ')" -eq 1 ]
  [[ "$output" == *ok ]]
}

@test "history_read: a missing file is fine" {
  run history_read 1000000
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "history_clear removes the file, and is fine when there is none" {
  history_record "$LIB" 1000000 12 0 "make build"
  history_clear
  [ ! -e "$FILE" ]
  run history_clear
  [ "$status" -eq 0 ]
}

@test "history_count counts valid entries" {
  put '1000000\t5\t0\tttys1\tTerminal\tp\ta' 'garbage' '1000001\t5\t0\tttys1\tTerminal\tp\tb'
  [ "$(history_count)" = 2 ]
}
