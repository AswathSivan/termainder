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
- `install.sh` with `--uninstall`.
