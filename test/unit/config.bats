#!/usr/bin/env bats
# The shared config file: read as data, validated, never sourced; environment variables win.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  # shellcheck source=lib/config.zsh
  source "$ROOT/lib/config.zsh"
  CFG="$BATS_TEST_TMPDIR/config"
  export TERMAINDER_CONFIG="$CFG"
  for k in $_TERMAINDER_KEYS; do unset "$k"; done
  unset XDG_CONFIG_HOME
}

# write <line>...: a private config file with these lines.
write() { printf '%s\n' "$@" > "$CFG"; chmod 600 "$CFG"; }

@test "the default path follows XDG: ~/.config/termainder/config" {
  unset TERMAINDER_CONFIG
  HOME=/h run config_path
  [ "$output" = /h/.config/termainder/config ]
}

@test "XDG_CONFIG_HOME moves the config file" {
  unset TERMAINDER_CONFIG
  XDG_CONFIG_HOME=/x HOME=/h run config_path
  [ "$output" = /x/termainder/config ]
}

@test "TERMAINDER_CONFIG overrides the path" {
  run config_path
  [ "$output" = "$CFG" ]
}

@test "a missing config file is fine" {
  run config_load
  [ "$status" -eq 0 ]
  [ -z "$_TERMAINDER_CONFIG_PROBLEM" ]
}

@test "known keys are loaded into the environment" {
  write 'TERMAINDER_THRESHOLD=25' 'TERMAINDER_SOUND_DONE=Hero' 'TERMAINDER_BACKEND=terminal-notifier'
  config_load
  [ "$TERMAINDER_THRESHOLD" = 25 ]
  [ "$TERMAINDER_SOUND_DONE" = Hero ]
  [ "$TERMAINDER_BACKEND" = terminal-notifier ]
}

@test "an exported variable already in the environment wins over the file" {
  write 'TERMAINDER_THRESHOLD=25'
  export TERMAINDER_THRESHOLD=5
  config_load
  [ "$TERMAINDER_THRESHOLD" = 5 ]
}

@test "values reach child processes (they are exported)" {
  write 'TERMAINDER_THRESHOLD=25'
  config_load
  [ "$(sh -c 'echo $TERMAINDER_THRESHOLD')" = 25 ]
}

@test "comments, blank lines, spaces around the line, quotes and Windows line endings are fine" {
  printf '# a comment\n\n   TERMAINDER_THRESHOLD = 30  \nTERMAINDER_SOUND_DONE="Pop"\r\nTERMAINDER_SOUND_FAIL='"'"'Basso'"'"'\n' > "$CFG"; chmod 600 "$CFG"
  config_load
  [ "$TERMAINDER_THRESHOLD" = 30 ]
  [ "$TERMAINDER_SOUND_DONE" = Pop ]
  [ "$TERMAINDER_SOUND_FAIL" = Basso ]
}

@test "an empty sound value means silent: the variable is set but empty" {
  write 'TERMAINDER_SOUND_DONE='
  config_load
  [ "${TERMAINDER_SOUND_DONE+set}" = set ]
  [ -z "$TERMAINDER_SOUND_DONE" ]
}

@test "an empty ignore list is allowed and means nothing is ignored" {
  write 'TERMAINDER_IGNORE='
  config_load
  [ "${TERMAINDER_IGNORE+set}" = set ]
  [ -z "$TERMAINDER_IGNORE" ]
}

@test "unknown keys are ignored and never exported" {
  write 'PATH=/evil' 'HOME=/evil' 'TERMAINDER_NOT_A_THING=1' 'LD_PRELOAD=x'
  config_load
  [ "$PATH" != /evil ]
  [ "$HOME" != /evil ]
  [ -z "${TERMAINDER_NOT_A_THING+set}" ]
  [ -z "${LD_PRELOAD+set}" ]
}

@test "invalid values are ignored, not half-applied" {
  write 'TERMAINDER_THRESHOLD=10s' 'TERMAINDER_ALWAYS=2' 'TERMAINDER_BACKEND=bogus' 'TERMAINDER_FOCUS=pane' 'TERMAINDER_REMIND_MINUTES=-1'
  config_load
  [ -z "${TERMAINDER_THRESHOLD+set}" ]
  [ -z "${TERMAINDER_ALWAYS+set}" ]
  [ -z "${TERMAINDER_BACKEND+set}" ]
  [ -z "${TERMAINDER_FOCUS+set}" ]
  [ -z "${TERMAINDER_REMIND_MINUTES+set}" ]
}

@test "valid values for the new options are accepted" {
  write 'TERMAINDER_REMIND_MINUTES=5' 'TERMAINDER_WORKERS=myjob other:work' 'TERMAINDER_AGENTS=mytool' 'TERMAINDER_FOCUS=app' 'TERMAINDER_IGNORE=vim less htop'
  config_load
  [ "$TERMAINDER_REMIND_MINUTES" = 5 ]
  [ "$TERMAINDER_WORKERS" = "myjob other:work" ]
  [ "$TERMAINDER_AGENTS" = mytool ]
  [ "$TERMAINDER_FOCUS" = app ]
  [ "$TERMAINDER_IGNORE" = "vim less htop" ]
}

@test "the file is data: command substitutions and lines that are commands never run" {
  write 'TERMAINDER_SOUND_DONE=$(touch "'"$BATS_TEST_TMPDIR"'/pwned1")' \
        'TERMAINDER_IGNORE=`touch '"$BATS_TEST_TMPDIR"'/pwned2`' \
        'touch '"$BATS_TEST_TMPDIR"'/pwned3' \
        'export TERMAINDER_ALWAYS=1' \
        'TERMAINDER_THRESHOLD=5; touch '"$BATS_TEST_TMPDIR"'/pwned4'
  config_load
  [ ! -e "$BATS_TEST_TMPDIR/pwned1" ]
  [ ! -e "$BATS_TEST_TMPDIR/pwned2" ]
  [ ! -e "$BATS_TEST_TMPDIR/pwned3" ]
  [ ! -e "$BATS_TEST_TMPDIR/pwned4" ]
  [ -z "${TERMAINDER_ALWAYS+set}" ]
  [ -z "${TERMAINDER_THRESHOLD+set}" ]
}

@test "a value with shell metacharacters is rejected" {
  write 'TERMAINDER_SOUND_DONE=Glass;ls' 'TERMAINDER_SOUND_FAIL=a|b' 'TERMAINDER_SOUND_ATTENTION=$HOME'
  config_load
  [ -z "${TERMAINDER_SOUND_DONE+set}" ]
  [ -z "${TERMAINDER_SOUND_FAIL+set}" ]
  [ -z "${TERMAINDER_SOUND_ATTENTION+set}" ]
}

@test "an over-long value is rejected" {
  long="$(printf 'a%.0s' {1..400})"
  write "TERMAINDER_SOUND_DONE=$long"
  config_load
  [ -z "${TERMAINDER_SOUND_DONE+set}" ]
}

@test "a group-writable file is ignored and the reason is recorded" {
  write 'TERMAINDER_THRESHOLD=25'
  chmod 664 "$CFG"
  config_load
  [ -z "${TERMAINDER_THRESHOLD+set}" ]
  [[ "$_TERMAINDER_CONFIG_PROBLEM" == *writable* ]]
}

@test "a world-writable file is ignored too" {
  write 'TERMAINDER_THRESHOLD=25'
  chmod 666 "$CFG"
  config_load
  [ -z "${TERMAINDER_THRESHOLD+set}" ]
  [[ "$_TERMAINDER_CONFIG_PROBLEM" == *writable* ]]
}

@test "a group-readable file is fine (only writable matters)" {
  write 'TERMAINDER_THRESHOLD=25'
  chmod 644 "$CFG"
  config_load
  [ "$TERMAINDER_THRESHOLD" = 25 ]
  [ -z "$_TERMAINDER_CONFIG_PROBLEM" ]
}

@test "config_load never fails the caller, even for a bad file" {
  write 'TERMAINDER_THRESHOLD=25'
  chmod 666 "$CFG"
  run config_load
  [ "$status" -eq 0 ]
}

# --- running shells pick up changes ---------------------------------------------

@test "config_refresh does nothing while the file is unchanged" {
  write 'TERMAINDER_THRESHOLD=25'
  touch -t 202601010000 "$CFG"
  config_load
  export TERMAINDER_THRESHOLD=99   # changed by hand; a refresh must not reload and overwrite it
  config_refresh
  [ "$TERMAINDER_THRESHOLD" = 99 ]
}

@test "config_refresh reloads when the file's modification time changes" {
  write 'TERMAINDER_THRESHOLD=25' 'TERMAINDER_SOUND_DONE=Hero'
  touch -t 202601010000 "$CFG"
  config_load
  [ "$TERMAINDER_THRESHOLD" = 25 ]
  write 'TERMAINDER_THRESHOLD=40'
  touch -t 202601010001 "$CFG"
  config_refresh
  [ "$TERMAINDER_THRESHOLD" = 40 ]
}

@test "a setting removed from the file stops applying after a refresh" {
  write 'TERMAINDER_THRESHOLD=25' 'TERMAINDER_SOUND_DONE=Hero'
  touch -t 202601010000 "$CFG"
  config_load
  write 'TERMAINDER_THRESHOLD=25'
  touch -t 202601010001 "$CFG"
  config_refresh
  [ -z "${TERMAINDER_SOUND_DONE+set}" ]
}

@test "a refresh never touches a variable you set yourself" {
  write 'TERMAINDER_THRESHOLD=25'
  touch -t 202601010000 "$CFG"
  export TERMAINDER_SOUND_DONE=Mine
  config_load
  write 'TERMAINDER_SOUND_DONE=Hero'
  touch -t 202601010001 "$CFG"
  config_refresh
  [ "$TERMAINDER_SOUND_DONE" = Mine ]
}

@test "deleting the file removes its settings on the next refresh" {
  write 'TERMAINDER_THRESHOLD=25'
  touch -t 202601010000 "$CFG"
  config_load
  rm "$CFG"
  config_refresh
  [ -z "${TERMAINDER_THRESHOLD+set}" ]
}

@test "TERMAINDER_HISTORY accepts 0 and 1 only" {
  write 'TERMAINDER_HISTORY=0'
  config_load
  [ "$TERMAINDER_HISTORY" = 0 ]
  unset TERMAINDER_HISTORY
  write 'TERMAINDER_HISTORY=2'
  config_load
  [ -z "${TERMAINDER_HISTORY+set}" ]
}
