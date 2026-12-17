# Window data spec

**Status:** a design record. The window mock-up was approved on 2026-12-16 and **nothing described here is built yet**. This page says what data the menu bar window needs, where each piece would come from, and how sure we are. It is the contract for `termainder status --json` (Phase 2), which the app (Phase 4) will read.

Open the mock-up to see what is described: [window-mockup.html](window-mockup.html). It is one self-contained page with made-up data. Open it in a browser.

## How to read the confidence marks

| Mark | Meaning |
|---|---|
| **Scanner** | Read from macOS at any time with `ps` and `lsof`. Needs no hook, works in every terminal. Reliable. |
| **Hook** | Reported by the zsh plugin when a command starts and ends. Only zsh, and only for commands run after the plugin loaded. |
| **Adapter** | Reported by a coding agent's own hook (see [INTEGRATIONS.md](../INTEGRATIONS.md)). Only for tools that have an adapter. |
| **Heuristic** | A guess built from the sources above. It can be wrong, so the window must word it as "possible". |
| **Not possible** | macOS does not let us see it. |

## What the window shows, and where it comes from

| Window element | Field | Source | Notes |
|---|---|---|---|
| Row title | `title` | Scanner, Hook | The program plus up to two plain words (`npm run dev`), **never** flags or values. Same privacy rule as notification banners. |
| Row detail line (agents) | `detail` | Adapter | For example what a Claude Code session is asking. Without an adapter this is empty. |
| Subtitle | `project`, `terminal.app` | Scanner | `project` is the git repository name of the working folder, or the folder name. `terminal.app` comes from walking up the process chain to the terminal application. |
| Elapsed time | `started_at` | Scanner | From the process start time. |
| Status dot, groups | `group` | Scanner, Hook, Adapter | See the grouping rules below. |
| `:3000` chip | `listening_ports` | Scanner | From `lsof`. |
| CPU and memory | `cpu_percent`, `memory_mb` | Scanner | From `ps`. `%cpu` is a decaying average over about a minute (per the `ps` manual), which is enough to spot a runaway process but not an exact reading. Check this when building. |
| Expanded detail: command | `command` | Scanner | The full command line **after redaction**. Shown only in the expanded row. |
| Expanded detail: folder, PID, terminal | `cwd`, `pid`, `terminal.tty` | Scanner | `cwd` from `lsof -d cwd`. |
| Finished rows | `result` | Hook | Exit code and duration need the hook. A command the scanner saw end without a hook shows as "ended", with no exit code. |
| "Needs you" rows and re-remind | `needs_you` | Adapter | Only tools with an adapter can say they are waiting for you. The scanner alone cannot. |
| Menu bar counts and icon state | derived | | Counted from the sessions above. |

## One session, as JSON

This is the shape the app would read. Field names may change while Phase 2 is built.

```json
{
  "schema": 1,
  "generated_at": "2026-12-16T17:12:00Z",
  "sessions": [
    {
      "id": "ttys004:41208:1765900000",
      "group": "attention",
      "title": "claude",
      "detail": "Allow edit to src/billing.ts?",
      "command": "claude",
      "project": "shop-api",
      "cwd": "/path/to/shop-api",
      "terminal": { "app": "Terminal", "tty": "/dev/ttys004", "exact_tab": true },
      "pid": 41208,
      "started_at": "2026-12-16T17:09:46Z",
      "cpu_percent": 3,
      "memory_mb": 410,
      "listening_ports": [],
      "agent": "claude-code",
      "needs_you": { "since": "2026-12-16T17:10:00Z", "reminders_sent": 0 },
      "result": null
    },
    {
      "id": "ttys010:cargo:1765899700",
      "group": "finished",
      "title": "cargo build",
      "project": "api-gateway",
      "terminal": { "app": "Ghostty", "tty": "/dev/ttys010", "exact_tab": false },
      "result": { "outcome": "failed", "exit_code": 101, "duration_seconds": 72, "finished_at": "2026-12-16T17:07:00Z" }
    }
  ]
}
```

The `id` combines the terminal, the process and its start time, so an id never points at a different process after a PID is reused.

## Grouping rules

| Group | Rule | Source |
|---|---|---|
| **Needs you** | An adapter says the tool is waiting for the user. | Adapter |
| **Agents** | The process name is in the agent registry (`claude`, `codex`, `gemini`, `aider`, `opencode`, `cursor-agent`, `copilot` and others). | Scanner |
| **Servers & workers** | The process listens on a TCP port, or it has run in the background longer than a set time. | Scanner |
| **Running** | A foreground command in a terminal that is not an agent or a server. | Scanner |
| **Idle terminals** | The foreground process of the terminal is the shell itself, waiting at a prompt. | Scanner |
| **Finished** | A command the hook saw end, or a process the scanner saw disappear. | Hook, Scanner |

A process matches the first rule that fits, in the order above.

Details that came from running the scanner on a real machine:
- Only processes **attached to a terminal** count. Without that, system services and editor helper processes that listen on ports would all look like servers.
- **An agent's own listening ports are not shown.** Agents open local ports for their own tooling, and those are not dev servers.
- A **background job** that is not a server, worker or agent is left out. termainder's own plugin starts background jobs, and they must not appear as work.
- A row aggregates its whole foreground process group: CPU and memory are summed, and ports are collected, across the helper processes of a command (`npm` and its `node` child).
- The row title is the program plus up to two plain words, and it **stops at the first flag, assignment, credential or URL**, so a flag's value can never appear in it.

## Actions and their safety rules

| Action | What it does | Safety rule |
|---|---|---|
| **Jump** | Brings the terminal to the front. | Terminal.app and iTerm2: selects the exact tab by its tty. Every other terminal and editor: brings the app to the front only, and says so. |
| **Stop** | Sends Ctrl-C (SIGINT) to the foreground process group of that terminal. | Asks first. Acts only on a process termainder listed in its latest scan. Checks that the PID still has the recorded start time before sending anything. Never offered for an idle shell, and never for your own shell. |
| **Force stop** | Sends SIGKILL. | Only offered after Ctrl-C failed, and asks a second time. |
| **Stop all** | Applies Stop to each server and worker. | Each one follows the same rules. A process that ignores Ctrl-C stays and offers Force stop. |
| **Dismiss, Clear** | Removes finished rows from the list. | Changes only termainder's own list. |
| **Mute, reminders** | Pauses notifications, or asks again after a delay. | App level. Never changes another program. |

## What the mock-up shows that is only partly possible

These need your attention, because the mock-up makes them look simpler than they are.

**1. The port-conflict card is a guess, not a lookup.**
- The mock-up shows "`next dev` could not start. Port 3000 is already used by `npm run dev`." That has two parts.
- **"Who is using port N"** is reliable for your own processes. It is a **Scanner** lookup with `lsof` (built as `termainder port`). `lsof` cannot see other users' processes, so a root-owned listener is detected only by a connect check, which says that something is listening but not what.
- **"This command failed because of that port"** is **Not possible** to read directly. macOS does not let one program read another terminal's output, so we cannot see the error text.
- The best we can do is a **Heuristic**: a command the hook saw fail quickly, whose command line looks like a dev server (words such as `dev`, `start`, `serve`, or a `--port N` flag), while a different process already listens on that port. The window would have to call this a **possible** conflict, and it only works in zsh with the hook.
- Earlier I described this feature as only needing `lsof`. That was too optimistic. Only the lookup is that simple.

**2. "Needs you" and re-remind only exist for tools with an adapter.** A coding agent without an adapter appears under Agents, but the window cannot tell when it is waiting for you.

**3. Finished results need the hook.** Without the zsh plugin there is no exit code or duration, only "ended".

**4. Jump cannot pick a pane in VS Code, Cursor, Zed, Ghostty, Warp and similar.** The mock-up already says so in its message.

**5. We cannot read terminal output.** Anything that needs the text of an error is a guess at best.

## Settings the window edits

The settings page edits the same options the shell code already reads from environment variables.

| Window setting | Option | Notes |
|---|---|---|
| Notify after | `TERMAINDER_THRESHOLD` | |
| Always notify | `TERMAINDER_ALWAYS` | |
| Stay quiet when the app is in front | `TERMAINDER_FOCUS=app` | |
| Show the full command in banners | `TERMAINDER_SHOW_COMMAND` | |
| Never notify for these programs | `TERMAINDER_IGNORE` | |
| Sounds for Finished, Failed, Needs you | `TERMAINDER_SOUND_DONE`, `_FAIL`, `_ATTENTION` | |
| Remind me again after | `TERMAINDER_REMIND_MINUTES` | Accepted by the config file today. Used by the app, and by the Claude hook if it ever repeats. |
| Menu bar shows, icon shows status, group by, show idle terminals | app only | Not read by the shell code. |
| Connected tools | managed by `termainder setup` | Each change keeps a backup and has an undo. |
| Open at login | app only | The macOS login item. |

**The problem:** environment variables are set in `~/.zshrc`, and a window cannot safely edit that. The decision is a **small shared config file**, described under [Decisions](#decisions).

## Decisions

Decided on 2026-12-16 by the project owner, who chose to follow common industry practice and the recommended defaults. Each decision says why. Anything marked "measure" is a starting value that Phase 2 must check.

| # | Question | Decision | Why |
|---|---|---|---|
| 1 | What is a "server or worker"? | A **server** is any process listening on a TCP port. A **worker** is a process matching a small default list (`queue:work`, `sidekiq`, `celery`, `horizon`, `resque`), and the user can **pin** any row as a worker. **No rule based on how long it has run.** | A time rule would file a long `make build` or a two-day agent session as a worker. A port and a visible list are predictable and can be explained to the user. |
| 2 | How is the project named? | The **git repository name** of the working folder, otherwise the folder name. | It matches how people name their work, and it is cheap to compute. |
| 3 | Where do settings and state live? | **Config:** `${XDG_CONFIG_HOME:-$HOME/.config}/termainder/config`, plain `KEY=value` lines using the existing option names. **State** (sessions, finished history): `~/Library/Application Support/termainder/`. Precedence, highest first: **environment variable, then config file, then built-in default.** | Separating human-editable config from app-managed state is the standard practice. `~/.config` is where command-line tools such as `git` keep config, and Application Support is Apple's place for app data. The window edits the config file instead of touching `~/.zshrc`. |
| 4 | Port conflicts | Ship the reliable **"who holds this port" lookup** first. The automatic "could not start" card stays a later, optional guess, always worded "possible". | The lookup is a plain `lsof` fact. The card has to guess from a failed command because we cannot read terminal output. |
| 5 | Scan frequency | Every **2 s** while the window is open, every **10 s** while it is closed and something is running, every **30 s** when everything is idle. Use **timer tolerance** so macOS can batch wake-ups, and **pause while the screen is locked or the Mac sleeps.** Measure the cost. | Polling is the main running cost. Adaptive polling, tolerance and pausing are the standard ways to keep a menu bar app light. |
| 6 | Finished history | Keep the **last 50 entries or 24 hours, whichever is less.** Store the **title only** (the program and up to two plain words), redacted; the full command line is not stored, because nothing in the window needs it. Files are readable only by the user (mode 0600). A **Clear history** button. | Commands can hold secrets, so keep little, for a short time, and redact before storing. |
| 7 | No zsh hook installed | The window works from the **scanner alone**, showing "ended" with no exit code. `termainder setup` offers the hook. | The product degrades gracefully instead of needing a full setup to be useful. |

### Measured scan cost (decision 5)

Measured on 2026-12-16 on the maintainer's Mac (Apple silicon, 23 terminal processes across 11 terminals), shell scanner, best of five:

| Part | Time |
|---|---|
| `ps` process list | about 40 ms |
| `lsof` listening ports | about 37 ms |
| `lsof` working folders | about 12 ms |
| parsing, classifying, rendering | about 24 ms |
| **One whole scan** | **about 113 ms** |

At the chosen intervals that is roughly 6% of one core every 2 s (window open), 1.2% every 10 s, and 0.4% every 30 s. The 2 s rate is higher than a menu bar app should use, so before the app polls that often, reduce the work per scan:

- Cache each process's folder and project (they rarely change), which saves the folder lookup and the project walk on most scans.
- Look up listening ports less often than the process list.
- In the app, read the process list natively instead of starting `ps` and `lsof` (the 40 ms floor of the shell scanner). The shell scanner stays as the reference implementation and the command-line tool.

These are not built. One machine, one run: treat the numbers as an order of magnitude.

### Rules that come with these decisions

- **The config file is read as data, never `source`d.** Sourcing a file runs whatever it contains, so the shell code reads it line by line, accepts only known keys, and validates each value (for example a threshold must be digits). Anything else is ignored.
- **The config file must not be group- or world-writable.** If it is, termainder ignores it and says so in `termainder doctor`.
- **Running shells pick up a change when the file's modification time changes.** The check is one `stat` per command, which is cheap.
- **A new option, `TERMAINDER_REMIND_MINUTES`,** carries the re-remind setting.
- **Idle polling is event-light.** Nothing runs between scans, and a scan never starts while the window is closed and nothing is running.

## Not in the first version

- **Keyboard navigation.** Left out on purpose.
- **Reading an agent's last message, or approving a request from the window.** Needs per-tool work we do not have.
- **History search and statistics.**
