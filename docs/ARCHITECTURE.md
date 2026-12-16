# Architecture

termainder notifies you when a terminal command or a Claude Code response finishes, only when you are away from the terminal.

## Principles

- **Pure logic is separate from macOS side effects.** The decision of whether to notify is a pure function, so it is unit-tested without a GUI. Anything that touches macOS (`osascript`, `lsappinfo`, `terminal-notifier`) sits behind a thin adapter.
- **No runtime dependencies in the core.** `osascript` ships with macOS. `terminal-notifier` is optional.
- **Safe by default.** Only notify for long commands, skip interactive programs, and never interpolate untrusted text into AppleScript or shell.

## Components

```
bin/termainder                CLI entry: notify, check, test, doctor, install
lib/decision.zsh              PURE: should we notify?
lib/focus.zsh                 frontmost app / tty detection, one adapter per terminal
lib/notify.zsh                osascript and terminal-notifier backends
lib/config.zsh                env vars and ~/.config/termainder/config
plugin/termainder.plugin.zsh  preexec / precmd hooks
integrations/claude-code/     Stop / Notification hook script and settings snippet
```

## Flow

1. `preexec` records the start time and command.
2. `precmd` computes duration and exit status.
3. `decision` combines duration, exit status, command, and focus state and returns notify or skip.
4. If notify, `notify` sends the notification through the configured backend.

The Claude Code hook enters at step 3 with the event data read from stdin.

## Focus detection

- **App level:** is the frontmost app a terminal? Works for any terminal. Code editors with an integrated terminal (VS Code, Cursor, Zed) count too, but only at app level: you are treated as present whenever the editor is frontmost, even if you are in another file.
- **Tab level:** Terminal.app and iTerm2 expose the selected tab's tty via AppleScript. If it differs from the tty of the finished shell, you are in another tab, so notify.

Each terminal adapter implements the same interface, so adding one is a single file.

## Testing

`bats-core` with stubs: fake `osascript`, `lsappinfo` and `terminal-notifier` scripts go first on `PATH`, and tests assert what was called. CI runs `shellcheck` and `bats` on a macOS runner.

## Decisions

- **Shell, not a compiled app:** one-line install, easy for contributors to read, and the hooks are shell anyway.
- **Notify on Claude Code via its hooks:** Claude Code runs as one long command, so a shell hook only fires when the session exits. Its own `Stop` and `Notification` hooks fire per response.
