#!/usr/bin/env bats
# setup: copy the files it is about to change, and keep only the last few copies.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  # shellcheck source=lib/setup.zsh
  source "$ROOT/lib/setup.zsh"
  B="$BATS_TEST_TMPDIR/backups"
  echo 'export FOO=bar' > "$BATS_TEST_TMPDIR/.zshrc"
  echo '{"model":"opus"}' > "$BATS_TEST_TMPDIR/settings.json"
}

@test "a backup holds a copy of each file under its own name and prints where it is" {
  run backup_make "$B" 20261217-100000 "$BATS_TEST_TMPDIR/.zshrc" "$BATS_TEST_TMPDIR/settings.json"
  [ "$status" -eq 0 ]
  [ "$output" = "$B/20261217-100000" ]
  [ "$(cat "$output/.zshrc")" = 'export FOO=bar' ]
  [ "$(cat "$output/settings.json")" = '{"model":"opus"}' ]
}

@test "backups are private: the folders are 0700 and the copies 0600" {
  backup_make "$B" 20261217-100000 "$BATS_TEST_TMPDIR/settings.json" >/dev/null
  [ "$(stat -f %Lp "$B")" = 700 ]
  [ "$(stat -f %Lp "$B/20261217-100000")" = 700 ]
  [ "$(stat -f %Lp "$B/20261217-100000/settings.json")" = 600 ]
}

@test "a file that does not exist is skipped" {
  run backup_make "$B" 20261217-100000 "$BATS_TEST_TMPDIR/nope" "$BATS_TEST_TMPDIR/.zshrc"
  [ "$status" -eq 0 ]
  [ -e "$output/.zshrc" ]
  [ ! -e "$output/nope" ]
}

@test "when nothing exists there is nothing to back up: no folder, no output" {
  run backup_make "$B" 20261217-100000 "$BATS_TEST_TMPDIR/nope"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ ! -e "$B/20261217-100000" ]
}

@test "a second backup in the same second never overwrites the first" {
  first="$(backup_make "$B" 20261217-100000 "$BATS_TEST_TMPDIR/.zshrc")"
  echo changed > "$BATS_TEST_TMPDIR/.zshrc"
  second="$(backup_make "$B" 20261217-100000 "$BATS_TEST_TMPDIR/.zshrc")"
  [ "$first" != "$second" ]
  [ "$(cat "$first/.zshrc")" = 'export FOO=bar' ]
  [ "$(cat "$second/.zshrc")" = changed ]
}

@test "a symlinked file is copied as its content" {
  ln -s "$BATS_TEST_TMPDIR/settings.json" "$BATS_TEST_TMPDIR/link.json"
  run backup_make "$B" 20261217-100000 "$BATS_TEST_TMPDIR/link.json"
  [ ! -L "$output/link.json" ]
  [ "$(cat "$output/link.json")" = '{"model":"opus"}' ]
}

@test "pruning keeps the newest ones and removes the oldest" {
  for s in 20261201-000000 20261202-000000 20261203-000000 20261204-000000; do
    backup_make "$B" "$s" "$BATS_TEST_TMPDIR/.zshrc" >/dev/null
  done
  run backup_prune "$B" 2
  [ "$status" -eq 0 ]
  [ ! -e "$B/20261201-000000" ]
  [ ! -e "$B/20261202-000000" ]
  [ -e "$B/20261203-000000" ]
  [ -e "$B/20261204-000000" ]
}

@test "pruning with fewer backups than the limit removes nothing" {
  backup_make "$B" 20261201-000000 "$BATS_TEST_TMPDIR/.zshrc" >/dev/null
  backup_prune "$B" 5
  [ -e "$B/20261201-000000" ]
}

@test "pruning never touches anything that is not a backup folder" {
  mkdir -p "$B/keepme" "$B/20261201-000000"
  echo notes > "$B/notes.txt"
  backup_prune "$B" 0
  [ -e "$B/keepme" ]
  [ -e "$B/notes.txt" ]
  [ ! -e "$B/20261201-000000" ]
}

@test "pruning on a missing folder is fine, and a bad limit is refused" {
  run backup_prune "$BATS_TEST_TMPDIR/none" 5
  [ "$status" -eq 0 ]
  run backup_prune "$B" lots
  [ "$status" -ne 0 ]
}
