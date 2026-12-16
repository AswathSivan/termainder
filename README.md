# termainder

Get a macOS notification when a terminal command or a Claude Code response finishes, but only when you are away from the terminal.

## Install

```sh
git clone https://github.com/AswathSivan/termainder.git
cd termainder
./install.sh
```

`install.sh` does three things. It adds the zsh plugin to `~/.zshrc`, links `termainder` into `~/.local/bin` (set `TERMAINDER_BIN_DIR` to change that), and prints the snippet for Claude Code (see [docs/CLAUDE_CODE.md](docs/CLAUDE_CODE.md)). Running it twice changes nothing. If `~/.local/bin` is not on your `PATH`, it tells you how to add it.

Keep the cloned folder: `~/.zshrc` and the command both point into it.

## Uninstall

```sh
./install.sh --uninstall
```

This removes the `~/.zshrc` line and the `termainder` link, and leaves everything else alone. Remove the termainder hooks from `~/.claude/settings.json` by hand.

## Commands

- `termainder test` sends a test notification.
- `termainder doctor` checks that the tools termainder needs are installed. macOS has no way to read notification permission, so run `test` to confirm notifications are allowed.
