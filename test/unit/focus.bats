#!/usr/bin/env bats

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  # shellcheck source=lib/focus.zsh
  source "$ROOT/lib/focus.zsh"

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

@test "1 for a terminal without a tab adapter (app-level only)" {
  STUB_BUNDLE=com.mitchellh.ghostty run focus_flag /dev/ttys001
  [ "$output" = 1 ]
  [ ! -e "$CALLS" ]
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

@test "falls back to app-level when the tab query fails" {
  STUB_BUNDLE=com.apple.Terminal STUB_OSA_FAIL=1 run focus_flag /dev/ttys001
  [ "$output" = 1 ]
}

@test "falls back to app-level when the shell's tty is unknown" {
  STUB_BUNDLE=com.apple.Terminal STUB_TTY=/dev/ttys002 run focus_flag ""
  [ "$output" = 1 ]
}

@test "1 for code editors with an integrated terminal (app-level only)" {
  for id in com.microsoft.VSCode com.microsoft.VSCodeInsiders com.todesktop.230313mzl4w4u92 dev.zed.Zed; do
    STUB_BUNDLE=$id run focus_flag /dev/ttys001
    [ "$output" = 1 ] || { echo "not focused: $id"; return 1; }
  done
  [ ! -e "$CALLS" ]
}
