<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/logo-dark.svg">
    <img src="assets/logo.svg" alt="termainder logo" width="96" height="96">
  </picture>
</p>

<h1 align="center">termainder</h1>

[![CI](https://github.com/AswathSivan/termainder/actions/workflows/ci.yml/badge.svg)](https://github.com/AswathSivan/termainder/actions/workflows/ci.yml)

Get a macOS notification, with a sound, when a terminal command or a Claude Code response finishes, but only when you are away from the terminal.

Start a long build, switch to something else, and termainder tells you when it is done, and whether it passed or failed.

## Requirements

- macOS with **zsh** (the default shell since macOS Catalina).
- Terminal.app and iTerm2 get tab-level detection: you are only "away" if you are in another tab or app. Other terminals (Ghostty, Warp, kitty, Alacritty, WezTerm, Hyper) and editors with a built-in terminal (VS Code, Cursor, Zed) are detected at app level.
- Claude Code is optional.

## Install

```sh
git clone https://github.com/AswathSivan/termainder.git
cd termainder
./install.sh
```

`install.sh` does three things:

1. Adds the zsh plugin to `~/.zshrc`.
2. Links `termainder` into `~/.local/bin` (set `TERMAINDER_BIN_DIR` to change that). If that folder is not on your `PATH`, it tells you how to add it.
3. Prints the snippet for Claude Code (see [docs/CLAUDE_CODE.md](docs/CLAUDE_CODE.md)).

Running it twice changes nothing. It refuses to overwrite a different `termainder` file that is already in the bin folder.

**Keep the cloned folder.** `~/.zshrc` and the command both point into it. To move it, run `./install.sh --uninstall` first, then install again from the new place.

Open a new terminal tab afterwards, because the plugin only loads in new shells.

## Check that it works

```sh
termainder doctor   # checks the tools termainder needs
termainder test     # sends a test notification with a sound
```

Then run `sleep 15`, switch to another app, and wait. You should get a banner and a sound. If you stay in the terminal, you will not, which is the point.

## How it works

- A zsh plugin records when each command starts and ends. A command that ran longer than the threshold (10 seconds by default) is a candidate.
- termainder asks macOS which app is in front and, for Terminal.app and iTerm2, which tab. If you are looking at the terminal that ran the command, it stays quiet.
- Otherwise it sends a notification: ✅ for success, ❌ for failure with the exit code, and a different sound for each.
- Claude Code runs as one long command, so it uses Claude Code's own hooks instead. You get a notification when a response finishes, and one when Claude is waiting for you.

Everything runs locally. termainder makes no network calls and collects nothing.

## Configuration

Set these in `~/.zshrc` (or in the environment Claude Code starts from).

| Variable | Default | What it does |
|---|---|---|
| `TERMAINDER_THRESHOLD` | `10` | Only notify for commands that ran at least this many seconds. A value that is not a number falls back to 10. |
| `TERMAINDER_IGNORE` | `vim less ssh top` | Programs that never notify. A space-separated list. |
| `TERMAINDER_ALWAYS` | `0` | Set to `1` to notify even when the terminal is in front. |
| `TERMAINDER_SHOW_COMMAND` | `0` | By default the banner shows only the program name (`curl`), because arguments often hold secrets. Set to `1` to show the whole command. |
| `TERMAINDER_SOUND_DONE` | `Glass` | Sound for a command that succeeded, and for a finished Claude Code response. |
| `TERMAINDER_SOUND_FAIL` | `Basso` | Sound for a command that failed. |
| `TERMAINDER_SOUND_ATTENTION` | `Ping` | Sound for "Claude Code needs you". |
| `TERMAINDER_SOUND` | unset | One sound for every event. A per-event variable above still wins. |
| `TERMAINDER_BACKEND` | `osascript` | `osascript` (built in) or `terminal-notifier` (`brew install terminal-notifier`). |

A sound variable set to an empty value means silent: `export TERMAINDER_SOUND_DONE=`.

Sound names are the macOS system sounds: Basso, Blow, Bottle, Frog, Funk, Glass, Hero, Morse, Ping, Pop, Purr, Sosumi, Submarine and Tink.

## Troubleshooting

**No banner at all.** Run `termainder test`. Notifications come from **Script Editor**, so open System Settings → Notifications → Script Editor and make sure Allow Notifications is on. Also check that no Focus mode is active. The entry only appears in that list after the first notification was sent.

**The banner disappears before I see it.** In the same Script Editor pane, set Alert Style to **Persistent**. The default, Temporary, hides it after a few seconds. In Notification Center it stays listed.

**No sound.** In the Script Editor pane, turn on **Play sound for notification**. Then check that the sound variables are not set to empty.

**I get a notification while I am looking at the terminal.** In Terminal.app and iTerm2, only the tab you are in counts as present. In other terminals and in editors with a built-in terminal, termainder only knows which app is in front, so any other app in front means "away".

**macOS may ask whether osascript can control Terminal.** If it does, allow it. termainder uses that to learn which tab is selected. If you decline, it falls back to the app-level check.

**Nothing happens in terminals that were already open.** The plugin loads when a shell starts. Open a new tab.

## Uninstall

```sh
./install.sh --uninstall
```

This removes the `~/.zshrc` line and the `termainder` link, and leaves everything else alone. Remove the termainder hooks from `~/.claude/settings.json` by hand.

## FAQ

**Does it work with bash or fish?** Not yet. It needs zsh.

**Does it work over ssh or in tmux?** Not yet. You are only notified for commands your local zsh runs.

**Why does the notification show the Script Editor icon?** termainder sends notifications through `osascript`, and macOS credits them to Script Editor. Branded notifications need a real app; see the [roadmap](docs/ROADMAP.md).

**Does it send my commands anywhere?** No. By default the banner does not even show the arguments.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Report security problems privately, as described in [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE). termainder is not affiliated with or endorsed by Anthropic, Apple, or any of the terminals named here. Claude Code, macOS, Terminal, iTerm2 and the other names are the property of their owners and are used only to say what termainder works with.
