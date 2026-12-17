# Architecture

termainder notifies you when a terminal command or a Claude Code response finishes, only when you are away from the terminal.

## Principles

- **Pure logic is separate from macOS side effects.** The decision of whether to notify is a pure function, so it is unit-tested without a GUI. Anything that touches macOS (`osascript`, `lsappinfo`, `terminal-notifier`) sits behind a thin adapter.
- **No runtime dependencies in the core.** `osascript` ships with macOS. `terminal-notifier` is optional.
- **Safe by default.** Only notify for long commands, skip interactive programs, and never interpolate untrusted text into AppleScript or shell.

## Components

```
bin/termainder                CLI entry: test, doctor, notify, --version
lib/decision.zsh              PURE: should we notify?
lib/focus.zsh                 frontmost app / tty detection, one adapter per terminal
lib/config.zsh                settings from the config file (read as data, validated), env vars win
lib/redact.awk                PURE: hides secret-looking parts of a command line (see docs/REDACTION.md)
lib/history.zsh               a private, bounded file of finished commands (title only, redacted)
lib/watch.awk                 the watcher's rules: previous state + observations in, notifications + new state out (pure)
lib/watch.zsh                 the watcher loop: lock, liveness checks, full scans, banners
lib/stop.zsh                  `termainder stop`: the safety checks, then Ctrl-C (or --force)
lib/scan.zsh                  the scanner: runs ps and lsof, finds the project, runs the pipeline
lib/scan.awk                  PURE: classifies processes into sessions (agent, server, running, idle)
lib/render.awk                PURE: sessions into a table or JSON
lib/notify.zsh                osascript and terminal-notifier backends
plugin/termainder.plugin.zsh  preexec / precmd hooks
integrations/claude-code/     Stop / Notification hook script and settings snippet
```

## Flow

1. `preexec` records the start time and command.
2. `precmd` computes duration and exit status.
3. `decision` combines duration, exit status, command, and focus state and returns notify or skip.
4. If notify, `notify` sends the notification through the configured backend.

The Claude Code hook and `termainder notify` enter at step 3: the hook with event data read from stdin, `notify` with the message on its command line. Both find their terminal with `process_tty`.

## Focus detection

The rule is **never hide a notification when unsure**. A notification is only suppressed when termainder can prove the shell that ran the command is the tab or pane in front.

- **Terminal.app and iTerm2:** the app is asked (AppleScript) for the tty of its selected tab or current session, and that is compared with the tty of the finished shell. Another window or tab of the same app means notify.
- **Every other terminal and editor terminal (VS Code, Cursor, Zed, Ghostty, Warp, kitty, Alacritty, WezTerm, Hyper):** these do not tell outside programs which window or pane is focused, so the answer is always "not focused" and termainder notifies.
- **Opt-in app level:** `TERMAINDER_FOCUS=app` treats any frontmost terminal app as focused, for people who use one pane at a time.
- **Finding the tty:** the zsh plugin has `$TTY`. The Claude Code hook and `termainder notify` have no terminal of their own, so `process_tty` walks up the process chain to the first ancestor that has one.

Adding exact support for another terminal means one more case in `_selected_tty`. A terminal with a scripting API (WezTerm, kitty) can report its focused pane; VS Code would need a small extension.

## Testing

`bats-core` with stubs: fake `osascript`, `lsappinfo` and `terminal-notifier` scripts go first on `PATH`, and tests assert what was called. CI runs `shellcheck` and `bats` on a macOS runner.

## Decisions

- **Shell, not a compiled app:** one-line install, easy for contributors to read, and the hooks are shell anyway.
- **Notify on Claude Code via its hooks:** Claude Code runs as one long command, so a shell hook only fires when the session exits. Its own `Stop` and `Notification` hooks fire per response.
