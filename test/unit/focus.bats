#!/usr/bin/env bats

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  # shellcheck source=lib/focus.zsh
  source "$ROOT/lib/focus.zsh"
  unset TERMAINDER_FOCUS

  STUBS="$BATS_TEST_TMPDIR/stubs"
  CALLS="$BATS_TEST_TMPDIR/calls"
  mkdir -p "$STUBS"
  # lsappinfo: reports $STUB_BUNDLE as the frontmost app; fails if STUB_LSAPPINFO_FAIL is set.
  cat > "$STUBS/lsappinfo" <<'STUB'
#!/bin/sh
[ -n "$STUB_LSAPPINFO_FAIL" ] && exit 1
case "$1" in
  front) echo "ASN:0x0-0x1:" ;;
  info) echo "\"CFBundleIdentifier\"=\"$STUB_BUNDLE\"" ;;
esac
STUB
  # osascript: records its arguments, prints $STUB_TTY; fails if STUB_OSA_FAIL is set.
  cat > "$STUBS/osascript" <<STUB
#!/bin/sh
printf '%s\n' "\$@" >> "$CALLS"
[ -n "\$STUB_OSA_FAIL" ] && exit 1
echo "\$STUB_TTY"
STUB
  chmod +x "$STUBS"/*
  PATH="$STUBS:$PATH"
}

# focus_flag <tty> prints 1 when you are looking at that shell's terminal, else 0.

@test "0 when the frontmost app is not a terminal" {
  STUB_BUNDLE=com.apple.Safari run focus_flag /dev/ttys001
  [ "$output" = 0 ]
}

@test "0 when the frontmost app cannot be determined" {
  STUB_LSAPPINFO_FAIL=1 run focus_flag /dev/ttys001
  [ "$output" = 0 ]
}

@test "0 for a terminal that cannot report its window: never hide a notification when unsure" {
  STUB_BUNDLE=com.mitchellh.ghostty run focus_flag /dev/ttys001
  [ "$output" = 0 ]
  [ ! -e "$CALLS" ]
}

@test "TERMAINDER_FOCUS=app: 1 for such a terminal while its app is in front" {
  STUB_BUNDLE=com.mitchellh.ghostty TERMAINDER_FOCUS=app run focus_flag /dev/ttys001
  [ "$output" = 1 ]
}

@test "Terminal.app: 1 when the selected tab is this shell's tty" {
  STUB_BUNDLE=com.apple.Terminal STUB_TTY=/dev/ttys001 run focus_flag /dev/ttys001
  [ "$output" = 1 ]
  grep -q 'Terminal' "$CALLS"
}

@test "Terminal.app: 0 when another tab is selected" {
  STUB_BUNDLE=com.apple.Terminal STUB_TTY=/dev/ttys002 run focus_flag /dev/ttys001
  [ "$output" = 0 ]
}

@test "iTerm2: compares the current session's tty" {
  STUB_BUNDLE=com.googlecode.iterm2 STUB_TTY=/dev/ttys001 run focus_flag /dev/ttys001
  [ "$output" = 1 ]
  grep -q 'iTerm2' "$CALLS"
  STUB_BUNDLE=com.googlecode.iterm2 STUB_TTY=/dev/ttys002 run focus_flag /dev/ttys001
  [ "$output" = 0 ]
}

@test "Terminal.app: another window in front means this shell is not the one you are in" {
  STUB_BUNDLE=com.apple.Terminal STUB_TTY=/dev/ttys009 run focus_flag /dev/ttys001
  [ "$output" = 0 ]
}

@test "0 when the tab query fails: cannot tell, so notify" {
  STUB_BUNDLE=com.apple.Terminal STUB_OSA_FAIL=1 run focus_flag /dev/ttys001
  [ "$output" = 0 ]
}

@test "TERMAINDER_FOCUS=app: 1 when the tab query fails" {
  STUB_BUNDLE=com.apple.Terminal STUB_OSA_FAIL=1 TERMAINDER_FOCUS=app run focus_flag /dev/ttys001
  [ "$output" = 1 ]
}

@test "0 when the shell's tty is unknown: cannot tell, so notify" {
  STUB_BUNDLE=com.apple.Terminal STUB_TTY=/dev/ttys002 run focus_flag ""
  [ "$output" = 0 ]
}

@test "code editors with an integrated terminal notify by default, and stay quiet with TERMAINDER_FOCUS=app" {
  for id in com.microsoft.VSCode com.microsoft.VSCodeInsiders com.todesktop.230313mzl4w4u92 dev.zed.Zed; do
    STUB_BUNDLE=$id run focus_flag /dev/ttys001
    [ "$output" = 0 ] || { echo "hid a notification in: $id"; return 1; }
    STUB_BUNDLE=$id TERMAINDER_FOCUS=app run focus_flag /dev/ttys001
    [ "$output" = 1 ] || { echo "app-level mode failed in: $id"; return 1; }
  done
  [ ! -e "$CALLS" ]
}

# process_tty <pid>: the terminal device of the nearest ancestor that has one.

ps_table() {
  cat > "$STUBS/ps" <<'STUB'
#!/bin/sh
# ps -o tty= -p PID   or   ps -o ppid= -p PID; $STUB_PS_TABLE lines: "pid tty ppid"
field=$2; pid=$4
line=$(grep "^$pid " "$STUB_PS_TABLE") || exit 1
case "$field" in tty=) echo "$line" | awk '{print $2}' ;; ppid=) echo "$line" | awk '{print $3}' ;; esac
STUB
  chmod +x "$STUBS/ps"
  export STUB_PS_TABLE="$BATS_TEST_TMPDIR/ps_table"
  printf '%s\n' "$@" > "$STUB_PS_TABLE"
}

@test "process_tty: a process with its own tty" {
  ps_table "100 ttys004 50"
  run process_tty 100
  [ "$status" -eq 0 ]
  [ "$output" = /dev/ttys004 ]
}

@test "process_tty: walks up to the first ancestor that has a tty" {
  ps_table "100 ?? 90" "90 ?? 80" "80 ttys002 1"
  run process_tty 100
  [ "$output" = /dev/ttys002 ]
}

@test "process_tty: fails when no ancestor has a tty" {
  ps_table "100 ?? 90" "90 ?? 1"
  run process_tty 100
  [ "$status" -ne 0 ]
  [ -z "$output" ]
}

@test "process_tty: a process that is its own parent cannot loop forever" {
  ps_table "100 ?? 100"
  run process_tty 100
  [ "$status" -eq 1 ]
}
