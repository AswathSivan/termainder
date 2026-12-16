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
- **"Who is using port N"** is reliable. It is a **Scanner** lookup with `lsof`, and it could be shown beside every port chip, or on demand.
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
| Remind me again after | new: `TERMAINDER_REMIND_MINUTES` | Used by the app, and by the Claude hook if it ever repeats. |
| Menu bar shows, icon shows status, group by, show idle terminals | app only | Not read by the shell code. |
| Connected tools | managed by `termainder setup` | Each change keeps a backup and has an undo. |
| Open at login | app only | The macOS login item. |

**The problem:** environment variables are set in `~/.zshrc`, and a window cannot safely edit that. The plan is a **small shared config file** in `~/Library/Application Support/termainder/`, in `KEY=value` form with the same names, that both the shell code and the app read. Environment variables would still override it. See the open questions.

## Open questions

1. **What is a "server or worker"?** Only things listening on a port, or also anything that has run in the background longer than some number of minutes (this catches queue workers, which have no port, and a long Claude session too)?
2. **What is the project name?** The git repository name, the folder name, or the folder name unless a repository is found?
3. **Config file:** is the location and format above right, and how do running shells notice a change (re-read when the file's modification time changes, or only at shell start)?
4. **Port conflicts:** ship the reliable "who holds this port" lookup first, and add the "possible conflict" guess later, or not at all?
5. **Scan frequency:** how often to scan while the window is open, and how rarely while it is closed. The CPU cost is not measured yet, and Phase 2's "done when" requires measuring it.
6. **Finished history:** how many entries and for how long are kept, given that commands can contain secrets?
7. **No hook installed:** the window works from the scanner alone, but with no exit codes. Is that acceptable as the default for a user who has not run setup?

## Not in the first version

- **Keyboard navigation.** Left out on purpose.
- **Reading an agent's last message, or approving a request from the window.** Needs per-tool work we do not have.
- **History search and statistics.**
