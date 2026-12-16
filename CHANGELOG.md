# Changelog

All notable changes to this project are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Decision engine: notify only for commands that run past a threshold, skip interactive programs, and skip while the terminal is focused.
- Focus detection: app-level check for common terminals, tab-level checks for Terminal.app and iTerm2, and app-level checks for VS Code, Cursor and Zed.
- Notification backends: `osascript` (default) and `terminal-notifier`. Command text is passed as an argument, never interpolated into AppleScript.
- zsh plugin using `preexec` and `precmd` hooks.
- Claude Code integration: `UserPromptSubmit`, `Stop` and `Notification` hooks.
- `termainder test` and `termainder doctor` commands.
- `install.sh` with `--uninstall`. It links `termainder` onto your `PATH` and refuses to overwrite a different file.
- Logo, a single-color menu bar icon and a GitHub social preview image in `assets/`.
- A distinct sound per event (finished, failed, needs you), set with `TERMAINDER_SOUND_DONE`, `TERMAINDER_SOUND_FAIL` and `TERMAINDER_SOUND_ATTENTION`.

### Changed

- Banners show only the program name by default, because command arguments can hold secrets. `TERMAINDER_SHOW_COMMAND=1` shows the whole command.
- A `TERMAINDER_THRESHOLD` that is not a number falls back to 10 instead of printing errors.

### Security

- The Claude Code hook no longer evaluates the contents of its start-time file as code, and exits 0 on a corrupt file.
