<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/logo-dark.svg">
    <img src="assets/logo.svg" alt="termainder logo" width="96" height="96">
  </picture>
</p>

<h1 align="center">termainder</h1>

[![CI](https://github.com/AswathSivan/termainder/actions/workflows/ci.yml/badge.svg)](https://github.com/AswathSivan/termainder/actions/workflows/ci.yml)

Get a macOS notification, with a sound, when a terminal command, script or tool finishes or needs you, but only when you are not looking at it. It works for anything that runs in a terminal, including the terminal inside an editor such as VS Code.

Start a long build, a test run or a coding agent, switch to something else, and termainder tells you when it is done, and whether it passed or failed.

## Requirements

- macOS. The automatic part (the plugin that watches your commands) needs **zsh**, the default shell since macOS Catalina. The `termainder notify` command works from any shell or script.
- Claude Code, or any other tool you want to connect, is optional.

**When are you "away"?** termainder only stays quiet when it can tell that the shell that ran the command is the tab or pane in front of you.

| Where it runs | What termainder knows | Result |
|---|---|---|
| Terminal.app, iTerm2 | The exact tab or pane in front | Quiet only if it is the one you are in. Another window or tab of the same app still notifies. |
| Any other terminal (Ghostty, Warp, kitty, Alacritty, WezTerm, Hyper) and editor terminals (VS Code, Cursor, Zed) | Only which app is in front, not which window or pane | Always notifies, so you never miss a result because you were in a different window or pane. |

If you work in one pane at a time in such a terminal and want quiet while it is in front, set `TERMAINDER_FOCUS=app`.

## Install

```sh
git clone https://github.com/AswathSivan/termainder.git
cd termainder
./install.sh
```

`install.sh` links `termainder` into `~/.local/bin` (set `TERMAINDER_BIN_DIR` to change that; if that folder is not on your `PATH` it tells you how to add it), then runs **`termainder setup`**.

### `termainder setup`

Setup shows each change as a diff before it makes it, and asks `[y/N]`. It then:

1. Adds one line to `~/.zshrc`: `eval "$(termainder init zsh)"`. That line asks `termainder` where the plugin is each time a shell starts, so it keeps working if the install folder moves.
2. Adds termainder's three hooks to `~/.claude/settings.json` for [Claude Code](docs/CLAUDE_CODE.md), next to any hooks you already have. If that file is not valid JSON, setup stops and changes nothing.
3. Copies the three sounds to `~/Library/Sounds` (set `TERMAINDER_SOUND_DIR` to change that).
4. Sends a test banner, and says what to check in System Settings if you do not see it.

Before it changes a file it copies the original to `~/Library/Application Support/termainder/backups/` (private, the last 5 are kept). Running it twice changes nothing.

**Start `watch` at login (optional).** `termainder setup --watch` also installs a LaunchAgent, `~/Library/LaunchAgents/com.termainder.watch.plist`, that runs [`termainder watch`](#get-told-when-something-ends-termainder-watch) when you log in and restarts it if it crashes. It is off unless you ask, because it keeps a small background process running. Its log is `~/Library/Application Support/termainder/watch.log`. `termainder doctor` reports whether it is running, and `setup --undo` stops and removes it.

Useful options: `termainder setup --dry-run` shows the diff and changes nothing, and `termainder setup --yes` (also `./install.sh --yes`) skips the question. A `~/.zshrc` that is a symlink is edited in place, so it stays a symlink.

**Keep the cloned folder.** The command links into it. To move it, run `./install.sh --uninstall` first, then install again from the new place.

Open a new terminal tab afterwards, because the plugin only loads in new shells.

## Check that it works

```sh
termainder doctor   # checks the tools and the setup, and prints the fix for anything wrong
termainder test     # sends a test notification with a sound
```

Then run `sleep 15`, switch to another app, and wait. You should get a banner and a sound. If you stay in the terminal, you will not, which is the point.

## Notify from anything

`termainder notify` raises a notification from any script, tool or agent. It uses the same away check, sounds and escaping as everything else.

```sh
make build; termainder notify "build finished"
termainder notify --event fail "deploy failed"
termainder notify --event attention "needs your input"
termainder notify --title backup "uploaded 2 GB"
```

| Option | Meaning |
|---|---|
| `--event done` (default), `fail`, `attention` | Picks the title (✅ Finished, ❌ Failed, 🔔 Needs you) and the sound. |
| `--title TEXT` | Replaces the title. |
| `--always` | Notifies even when you are in the tab it ran from. `TERMAINDER_ALWAYS=1` does the same. |
| `--` | Ends the options, so a message can start with a dash. |

The message is one short line (longer text is cut). There is no duration threshold, because the caller decides when something is worth a notification. It exits 0 whether or not it notified, and 2 for a usage error.

## See what is running

```sh
termainder status          # a table
termainder status --json   # the same data, for other tools
```

```
GROUP    TITLE                      PROJECT          APP        TTY       UP       PORT        CPU   MEM
agent    claude                     shop-api         Terminal   ttys000   2d 8h    -           1%    150M
server   npm run dev                web-client       VS Code    ttys003   1d 4h    3000        0%    40M
running  make test                  api-gateway      Ghostty    ttys004   0:41     -           78%   20M
idle     zsh                        shop-api         Terminal   ttys002   3h 10m   -           0%    1M
done     npm test                   web-client       VS Code    ttys005   5m ago   ok 38s
failed   cargo build                api-gateway      Ghostty    ttys011   12m ago  exit 101 1m 12s
```

It lists what is running in every terminal on this Mac, including editor terminals and terminals that were open before you installed termainder, and it works from any shell. A **server** is anything listening on a port, and a **worker** matches a short list (`queue:work`, `sidekiq`, `celery`, `horizon`, `resque`). Agents such as Claude Code, Codex and Aider are recognised by name.

This is new and not released yet. Not shown yet: whether an agent is waiting for you, and stopping a process. The title is the program plus up to two plain words, and it stops at the first flag, assignment, credential or URL, so the value of a flag never appears. A secret typed as a bare word right after the program (`mycli login hunter2`) is not recognised and can appear in it.

### Get told when something ends (`termainder watch`)

```sh
termainder watch
```

Run it in a tab and leave it. It notices when an agent, a dev server, a queue worker or a long command you were running has gone, in **any terminal and any shell**, with no hook. It is the way to cover bash, fish and terminals where the zsh plugin is not loaded. To start it at every login without keeping a tab open, run `termainder setup --watch` (see below).

What you get, and what you do not:

- **"Stopped", not "finished" or "crashed".** A scan can see that a process is gone but not its exit code, so the banner says `Stopped`. An agent or command gets the done sound; a server or worker gets the attention sound.
- **Closing a tab is silent.** If the shell the command ran in is gone too, you closed the window, and nothing is sent.
- **A server that restarts itself is silent** if it is back within about 10 seconds (nodemon, a file watcher).
- **No duplicates with the zsh plugin.** If the plugin already reported that command in that terminal, `watch` stays quiet.
- **Never a storm.** Several endings in one scan become one notification, and at most 5 are sent a minute.
- **After the Mac sleeps it relearns quietly** instead of reporting what changed meanwhile.
- **Same away rule as everywhere:** no banner for a terminal you are looking at (Terminal.app and iTerm2).
- **Only things up for at least `TERMAINDER_THRESHOLD` seconds** (and not in `TERMAINDER_IGNORE`) are tracked.

It costs almost nothing: a quiet cycle only asks "is this process still alive?", and the full scan (`ps` and `lsof`) runs every 30 seconds, or each cycle while something waits out its 10 second grace period. Only one watcher runs at a time, and Ctrl-C or `SIGTERM` stops it cleanly. It keeps nothing on disk except a lock file, so after a restart it simply relearns. Log lines go to standard error and contain only titles.

Limits: a process id reused by something new is caught by comparing start times, but a zombie (exited, not yet collected) counts as alive for a moment. `watch` does not know why something stopped.

### Stop something (`termainder stop`)

```sh
termainder stop 632
```

```
Stop npm run dev (pid 632, in ttys003)? [y/N] y
Stopped npm run dev (pid 632).
```

Take the pid from `termainder status`. `stop` is the one command that can end someone's work, so it is strict:

- **Only what `status` shows right now.** Any other pid is refused, and so are idle shells, pid 1, processes of other users, itself, and the shell or terminal it is running in.
- **It asks first.** With no keyboard to answer (a script), it refuses unless you add `--yes`. For a coding agent the question warns that it may be mid-task.
- **It sends Ctrl-C**, the same as pressing it in the terminal, to the whole group the command runs in, and waits 5 seconds. If the process ignores it, `stop` says so and leaves it running. It never escalates by itself.
- **`--force`** sends a polite `TERM` first and only then `KILL`.
- **A reused pid is never hit.** The start time is checked again just before the signal, and nothing is sent if it changed.

Exit status: 0 stopped, 1 refused or still running, 2 bad usage.

### Who is using a port

```sh
termainder port 3000
```

```
Port 3000 is in use by 1 process.

node next dev  (pid 633)  up 23h 15m  CPU 12%  469M
  started by npm run dev in ttys003 (VS Code), project web-client
```

It answers the question you ask when a dev server will not start. It finds the process, what started it, which terminal it is in and its project, and it also finds processes that are not in a terminal (a system service, a container backend). `termainder port 3000 --json` gives the same answer for other tools.

The exit code is **0 when the port is in use, 1 when it is free, 2 for bad input**, so `termainder port 3000 || npm run dev` works. If none of your processes hold the port but something accepts connections on it, termainder says so, for example a listener started with `sudo`, instead of calling the port free. One limit: that check connects to `127.0.0.1`, so a service bound only to a LAN address would not be noticed.

### Finished commands and history

When a command that is long enough to matter (at least `TERMAINDER_THRESHOLD` seconds, and not an ignored program) finishes in a zsh terminal, termainder keeps one short record, and `termainder status` lists it under **done** or **failed** with how long ago it ended and how long it took.

- **What is stored:** the finish time, duration, exit code, terminal, project, and the **title only** (the program and up to two plain words). Never the full command line, and the title is passed through redaction first. A secret typed as a bare word right after the program is the one thing this cannot catch, and the title would keep it (see [SECURITY.md](SECURITY.md)); `TERMAINDER_HISTORY=0` avoids storing anything.
- **Where:** `~/Library/Application Support/termainder/history`, readable only by you (folder `0700`, file `0600`). Nothing leaves your Mac.
- **How long:** the last 50 entries, and nothing older than 24 hours. The file is trimmed to stay small.
- **Turn it off:** `TERMAINDER_HISTORY=0`. **Clear it:** `termainder history clear`. `termainder doctor` shows where the file is and warns if its folder is readable by others.

## How it works

- A zsh plugin records when each command starts and ends. A command that ran longer than the threshold (10 seconds by default) is a candidate.
- termainder checks whether you are looking at the tab or pane that ran the command (see the table above). If you are, it stays quiet.
- Otherwise it sends a notification: ✅ for success, ❌ for failure with the exit code, and a different sound for each.
- Tools that run as one long command, such as a coding agent, only finish when you quit them. They can call `termainder notify` from their own hooks for each step, and there is a ready-made hook for Claude Code.

Everything runs locally. termainder makes no network calls and collects nothing.

## Configuration

Settings can live in a **config file**, as environment variables, or both. Precedence, highest first: **environment variable, then config file, then the built-in default.**

The config file is `~/.config/termainder/config` (or `$XDG_CONFIG_HOME/termainder/config`). It is plain `KEY=value` lines using the names below:

```sh
# ~/.config/termainder/config
TERMAINDER_THRESHOLD=20
TERMAINDER_SOUND_DONE=Hero
TERMAINDER_IGNORE=vim less ssh top htop
TERMAINDER_WORKERS=my-queue-runner
```

```sh
mkdir -p ~/.config/termainder
chmod 600 ~/.config/termainder/config   # a file others can write is ignored
termainder doctor                        # shows which config file is in use, or why one is ignored
```

- A running shell picks up an edit to the file by itself, so you do not need to open a new tab. Environment variables are read when the shell starts, so a change to one needs a new tab.
- The file is read as plain data and never run as a script. Lines that are not a known setting, or whose value is not valid, are ignored.
- To use a different file, set `TERMAINDER_CONFIG` to its path.

| Variable | Default | What it does |
|---|---|---|
| `TERMAINDER_THRESHOLD` | `10` | Only notify for commands that ran at least this many seconds. A value that is not a number falls back to 10. |
| `TERMAINDER_IGNORE` | `vim less ssh top` | Programs that never notify. A space-separated list. |
| `TERMAINDER_ALWAYS` | `0` | Set to `1` to notify even when you are looking at the terminal that ran the command. |
| `TERMAINDER_FOCUS` | unset | Set to `app` to stay quiet whenever a terminal app is in front, even if it is a different window or pane. Without it, only Terminal.app and iTerm2 can be quiet, because only they say which window you are in. |
| `TERMAINDER_SHOW_COMMAND` | `0` | By default the banner shows only the program name (`curl`), because arguments often hold secrets. Set to `1` to show the whole command. |
| `TERMAINDER_SOUND_DONE` | termainder's own sound (`Glass` if not installed) | Sound for a command that succeeded, and for a finished Claude Code response. |
| `TERMAINDER_SOUND_FAIL` | termainder's own sound (`Basso` if not installed) | Sound for a command that failed. |
| `TERMAINDER_SOUND_ATTENTION` | termainder's own sound (`Ping` if not installed) | Sound for "Claude Code needs you". |
| `TERMAINDER_SOUND` | unset | One sound for every event. A per-event variable above still wins. |
| `TERMAINDER_HISTORY` | `1` | Set to `0` to stop keeping a record of finished commands and to hide the finished list in `termainder status`. |
| `TERMAINDER_STATE_DIR` | `~/Library/Application Support/termainder` | Where the history is kept. |
| `TERMAINDER_REMIND_MINUTES` | unset | How long before something that needs you is raised again. Used by the menu bar app, which is not built yet. |
| `TERMAINDER_WORKERS` | unset | Extra program names that `termainder status` shows as workers, in addition to `queue:work`, `sidekiq`, `celery`, `horizon` and `resque`. |
| `TERMAINDER_AGENTS` | unset | Extra program names that `termainder status` shows as agents, in addition to `claude`, `codex`, `gemini`, `aider`, `opencode`, `cursor-agent` and `copilot`. |
| `TERMAINDER_BACKEND` | `osascript` | `osascript` (built in) or `terminal-notifier` (`brew install terminal-notifier`). |

A sound variable set to an empty value means silent: `export TERMAINDER_SOUND_DONE=`.

A sound is the name of any sound macOS knows: the system sounds (Basso, Blow, Bottle, Frog, Funk, Glass, Hero, Morse, Ping, Pop, Purr, Sosumi, Submarine, Tink) or any file you put in `~/Library/Sounds`.

termainder ships three short sounds of its own, one per event, in `assets/sounds`. `termainder setup` copies them to `~/Library/Sounds` (set `TERMAINDER_SOUND_DIR` to use another folder). They are generated by [`tools/make-sounds.py`](tools/make-sounds.py) from plain sine waves and are covered by the same MIT license as the code. Until they are installed, termainder uses the system sounds above.

## Troubleshooting

**No banner at all.** Run `termainder test`. Notifications come from **Script Editor**, so open System Settings → Notifications → Script Editor and make sure Allow Notifications is on. Also check that no Focus mode is active. The entry only appears in that list after the first notification was sent.

**The banner disappears before I see it.** In the same Script Editor pane, set Alert Style to **Persistent**. The default, Temporary, hides it after a few seconds. In Notification Center it stays listed.

**No sound.** In the Script Editor pane, turn on **Play sound for notification**. Then check that the sound variables are not set to empty.

**I get a notification while I am looking at the terminal.** In Terminal.app and iTerm2, only the exact tab or pane you are in counts as present. In every other terminal, and in editors with a built-in terminal, termainder cannot tell which window or pane you are in, so it notifies rather than risk hiding a result. If you only ever use one pane there, set `TERMAINDER_FOCUS=app` to stay quiet while that app is in front.

**macOS may ask whether osascript can control Terminal.** If it does, allow it. termainder uses that to learn which tab is selected. If you decline, termainder cannot tell which tab you are in, so it notifies.

**Nothing happens in terminals that were already open.** The plugin loads when a shell starts. Open a new tab.

## Uninstall

```sh
termainder setup --undo
```

This shows what it will remove, asks, backs up the files, then removes the `~/.zshrc` line, termainder's hooks from `~/.claude/settings.json`, its three sound files and the `watch` LaunchAgent if you installed it. Your other settings, hooks and sounds stay. Add `--dry-run` to only look. The `termainder` command itself stays installed. Remove it with `./install.sh --uninstall` (which also runs the undo without asking), or delete the folder you cloned.

## FAQ

**Is it only for Claude Code?** No. The plugin notifies for any command you run in zsh, and `termainder notify` lets any tool or script raise a notification. Claude Code is the one ready-made integration so far. How other coding agents (Codex CLI, Gemini CLI, GitHub Copilot CLI, Aider and more) can connect is planned in [docs/INTEGRATIONS.md](docs/INTEGRATIONS.md); none of those is verified yet.

**Does it work in the VS Code terminal?** Yes. VS Code does not tell other programs which terminal pane is in front, so termainder always notifies there (unless you set `TERMAINDER_FOCUS=app`).

**Does it work with bash or fish?** The automatic plugin needs zsh. For other shells, run [`termainder watch`](#get-told-when-something-ends-termainder-watch), which notices when a command, server or agent ends in any terminal and shell, and `termainder notify` works from any shell.

**Does it work over ssh or in tmux?** Not yet. You are only notified for commands your local zsh runs.

**Why does the notification show the Script Editor icon?** termainder sends notifications through `osascript`, and macOS credits them to Script Editor. Branded notifications need a real app; see the [roadmap](docs/ROADMAP.md).

**Does it send my commands anywhere?** No. By default the banner does not even show the arguments.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Report security problems privately, as described in [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE). termainder is not affiliated with or endorsed by Anthropic, Apple, or any of the terminals named here. Claude Code, macOS, Terminal, iTerm2 and the other names are the property of their owners and are used only to say what termainder works with.
