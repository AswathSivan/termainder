# Roadmap

Progress toward v0.1.0. Every milestone is built test-first (red, green, refactor); see [CLAUDE.md](../CLAUDE.md).

- [x] **1. Scaffold**: MIT license, Makefile (`make test`, `make lint`), CI on a macOS runner, `bats-core` and `shellcheck` set up, a failing smoke test.
- [ ] **2. Decision engine (pure)**: `should_notify(duration, exit, command, focused)`. Covers the threshold, the ignore list, interactive programs and a focused terminal.
- [ ] **3. Notify backends**: message formatting (success or failure, command, duration, exit code) and escaping so command text cannot inject AppleScript. `osascript` by default, `terminal-notifier` optional.
- [ ] **4. Focus detection**: app-level frontmost check, then tab-level adapters for Terminal.app and iTerm2 (tty comparison). Other terminals fall back to app-level.
- [ ] **5. zsh plugin**: `preexec` and `precmd` hooks that capture the real exit status and do not break other hooks. Integration-tested with stubs.
- [ ] **6. Claude Code integration**: `Stop` and `Notification` hook script plus a documented `settings.json` snippet, reusing the decision engine.
- [ ] **7. CLI and install**: `termainder test`, `termainder doctor` (notification permission and dependency checks), `install.sh`.
- [ ] **8. Docs and release**: README (quickstart, how it works, FAQ, troubleshooting), CONTRIBUTING, CODE_OF_CONDUCT, SECURITY, issue and PR templates, CHANGELOG, tag v0.1.0.

## After v0.1.0

- Homebrew formula
- Adapters for more terminals (Ghostty, Warp, kitty)
- tmux and ssh support

## Defaults

| Setting | Default |
|---|---|
| `TERMAINDER_THRESHOLD` | 10 seconds |
| `TERMAINDER_IGNORE` | `vim less ssh top` |
| `TERMAINDER_SOUND` | none |
| `TERMAINDER_BACKEND` | `osascript` |
| `TERMAINDER_ALWAYS` | off (skip when the terminal is focused) |
