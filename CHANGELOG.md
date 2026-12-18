# Changelog

All notable changes to this project are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- **`termainder setup`** sets everything up in one step: the `.zshrc` line, the Claude Code hooks (merged into `~/.claude/settings.json` next to your own) and the sounds, then sends a test banner. It shows each change as a diff, asks first (`--yes` to skip, `--dry-run` to only look), and backs up the original files to a private folder (the last 5 are kept). It refuses an invalid `settings.json`, keeps a symlinked `.zshrc` a symlink, and running it twice changes nothing.
- **`termainder setup --undo`** removes exactly what setup added and nothing else.
- **`termainder init zsh`** prints the line that loads the plugin from wherever termainder is installed. The `.zshrc` line now runs it (`eval "$(termainder init zsh)"`) so it survives a move or a Homebrew upgrade. An older `install.sh` line is replaced.

- **`termainder setup --watch`** also starts `termainder watch` at login, through a LaunchAgent that restarts it if it crashes. It is opt-in. `setup --undo` stops and removes it, and `doctor` reports whether it is running.

- **Homebrew packaging** (not published yet): `packaging/homebrew/make-formula <version> <sha256>` prints the formula for a release, and `packaging/homebrew/README.md` explains how to publish the tap.

### Changed

- `termainder doctor` now also checks the setup: the command on `PATH`, the `.zshrc` line (and an older `install.sh` line), the Claude Code hooks (all three events, and that the file they call exists) the sounds and the `watch` LaunchAgent. Each problem is a `warning` with the fix. They do not change the exit code, because the hooks are optional.
- `install.sh` now links the command and runs `termainder setup` (`--yes` to skip the question). `install.sh --uninstall` runs `setup --undo --yes` and removes the link. It no longer prints the Claude hooks snippet to paste: setup writes it.

## [0.2.0] - 2026-12-17

### Fixed

- `termainder status` no longer lists itself as a running command.

### Changed

- A command you end yourself with Ctrl-C (exit 130) no longer raises a "Failed" notification. A kill from outside (exit 143 or 137) still does.

### Added

- **`termainder stop <pid>`** ends one process that `termainder status` shows, with Ctrl-C by default and `--force` (TERM, then KILL). It refuses anything not currently tracked, idle shells, pid 1, other users' processes, itself and its own shell or terminal; it asks first (or needs `--yes`); it re-checks the start time before signalling; and it never escalates on its own.
- **`termainder watch`** notices when a tracked agent, server, worker or long command has ended, in any terminal and shell, and sends a `Stopped` notification. Closing a tab, a server restarting within 10 seconds and a command the zsh plugin already reported are silent; bursts are grouped and capped at 5 a minute; after a sleep it relearns quietly. One instance at a time (lock file), clean `SIGTERM`.
- **`termainder port <number>`** says which process holds a TCP port, what started it, where it runs and its project, including processes that are not in a terminal. Exit code 0 when in use, 1 when free, 2 for bad input; `--json` for tools. If nothing of yours holds the port but something accepts connections, it says so instead of reporting the port free.
- **Finished commands in `termainder status`.** The zsh plugin keeps a short private history (the last 50 entries or 24 hours) of commands that ran long enough to matter, with exit code and duration. Only the row title is stored, never the full command line, and it is redacted first. The folder is `0700` and the file `0600`. `TERMAINDER_HISTORY=0` turns it off, `termainder history clear` empties it, and `termainder doctor` reports it.
- Best-effort **redaction** of secret-looking parts of a command line (see `docs/REDACTION.md`).
- A **config file**, `~/.config/termainder/config`, for every setting. Environment variables still win. It is read as data and never run, only known keys with valid values apply, and a file that others can write is ignored. A running shell picks up edits without a new tab, and `termainder doctor` shows which file is used or why it is ignored.
- `TERMAINDER_WORKERS` and `TERMAINDER_AGENTS` add names to what `termainder status` recognises. `TERMAINDER_REMIND_MINUTES` is reserved for the app.
- `termainder status` and `termainder status --json`: everything running in every terminal on this Mac, grouped as agents, servers and workers, running commands and idle terminals, with uptime, CPU, memory, listening ports, working folder, project and terminal app. The title stops at the first flag, assignment, credential or URL, so a flag's value never appears in it.

## [0.1.0] - 2026-12-16

First release.

### Added

- **zsh plugin.** Notifies when a command that ran at least `TERMAINDER_THRESHOLD` seconds (default 10) finishes: ✅ for success, ❌ for failure with the exit code. Programs in `TERMAINDER_IGNORE` (default `vim less ssh top`) never notify.
- **`termainder notify`.** Raises a notification from any script, tool or agent, with `--event done|fail|attention`, `--title` and `--always`.
- **Away detection.** A notification is hidden only when termainder can prove you are in the tab or pane that ran the command, which Terminal.app and iTerm2 report. Everywhere else, including VS Code, Cursor, Zed, Ghostty, Warp, kitty, Alacritty, WezTerm and Hyper, it always notifies, so a result is never hidden because another window or pane of the same app was in front. `TERMAINDER_FOCUS=app` stays quiet whenever a terminal app is in front.
- **Claude Code hook.** Notifies when a response finishes and when Claude needs you, using `UserPromptSubmit`, `Stop` and `Notification` hooks.
- **Sounds.** termainder's own three sounds for finished, failed and needs-you, generated by `tools/make-sounds.py` and installed to `~/Library/Sounds`. Set `TERMAINDER_SOUND_DONE`, `TERMAINDER_SOUND_FAIL` and `TERMAINDER_SOUND_ATTENTION` (or `TERMAINDER_SOUND` for all), where an empty value means silent. System sounds are the fallback.
- **Private banners.** A banner shows only the program name (`curl`), because command arguments can hold secrets. `TERMAINDER_SHOW_COMMAND=1` shows the whole command.
- **`termainder test` and `termainder doctor`.** Send a test notification, and check the tools termainder needs and the macOS notification settings.
- **`install.sh`.** Adds the plugin to `~/.zshrc`, links `termainder` onto your `PATH` and installs the sounds. Safe to run twice, refuses to overwrite a different `termainder` file, and `--uninstall` removes only what it added.
- **Backends.** `osascript` (default) and `terminal-notifier` (`TERMAINDER_BACKEND`).
- **Logo and brand assets** in `assets/`: light, dark and single-color menu bar versions, and a GitHub social preview image.

### Security

- Command text, messages and titles are only ever passed to `osascript` or `terminal-notifier` as arguments, never interpolated into AppleScript or a shell string.
- The Claude Code hook treats its start-time file as untrusted input and always exits 0.

[Unreleased]: https://github.com/AswathSivan/termainder/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/AswathSivan/termainder/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/AswathSivan/termainder/releases/tag/v0.1.0
