# Roadmap

termainder is growing from a notifier into a **mission control for your terminals**: one small menu bar window that shows everything running in every terminal (normal terminals and IDE terminals), tells you when something finishes or needs you, and lets you manage it.

Every phase is built test-first (red, green, refactor); see [CLAUDE.md](../CLAUDE.md). The whole project stays **free to build, run and distribute**: no paid accounts, no paid services.

## The plan on one page

| Phase | Version | Name | What you get | Rough size |
|---|---|---|---|---|
| 0 | | Notifier core | Done. A notification when a zsh command or Claude Code response finishes and you are away. | done |
| 1 | v0.1.0 | Reliable notifier | Our own sounds, safer banners, the logo, complete docs, a first public release. | done (released 2026-12-16) |
| 2 | v0.2.0 | See everything | The engine: finds everything running in every terminal, with `termainder status` and a safe `stop`. No window yet. | done (2026-12-17) |
| 3 | v0.3 | Easy install | `brew install termainder` and one `termainder setup` command, with an undo. Includes ready-made integrations for other coding agents (Codex, Gemini CLI, Copilot CLI, Aider). | in progress (see [Where we are now](#where-we-are-now)) |
| 4 | v0.4 | The app | The menu bar window: live list, Stop, Jump to the tab, settings. | 4 to 8 weeks |
| 5 | v0.5 | More of the Mac | bash and fish, tmux and ssh, more terminals, Docker. | open ended |

The sizes are rough guesses for part-time work. They will change as we learn. Phase 4 is the biggest and least certain.

**Why this order:** each phase works on its own and can be released. Phase 2 is the engine the app needs, so the app in Phase 4 is only a window onto something already tested. Phase 3 comes before the app so there is already an easy way to install it.

## Where we are now

*As of 2026-12-18. Phase 3 is in progress. All work is committed; the tests (512) and lint pass.*

**Works and is tested (stubbed macOS tools):** `termainder setup` (zsh line, Claude Code hooks, sounds, test banner, diff and backup), `setup --undo`, `setup --watch` (LaunchAgent), `init zsh`, a bigger `doctor`, `install.sh` as a thin wrapper, and the Homebrew formula generator.

**Not yet checked on a real Mac:**
- the `setup --watch` LaunchAgent actually loading in launchd
- a real `brew install` (no tap or tagged release exists yet)
- the Claude Code hooks firing after `setup` wrote them
- the whole flow on a clean account

**Waiting on you (git and GitHub steps):**
1. Tag and release `v0.2.0` (only `v0.1.0` is tagged so far).
2. Create the `AswathSivan/homebrew-termainder` repository and publish the formula, following `packaging/homebrew/README.md`. Run `brew audit --strict --new` first.
3. Live-check `setup --watch` and `brew install`.
4. Phase 1 leftovers: the trademark search, and uploading `assets/social-preview.png` in the repo settings.

**Next to build:**
1. Agent integrations (Aider, Codex CLI, Gemini CLI, Copilot CLI), one at a time, test first from each tool's official documentation, verified only after a live run.
2. `setup` offering each integration.
3. The clean-Mac test, then release v0.3.0.

**Known rough edges (decided to leave for now):**
- `stop --force` ends in exit 143 or 137, which can still raise a "Failed" banner for something you asked for.
- `status` shows a Ctrl-C'd command as `failed ... exit 130`; it could read `stopped`.
- `setup --undo` can leave `~/.claude/settings.json` as `{}` when only termainder's hooks were in it.

## How it will work (the idea in plain words)

Two sources of information, merged by terminal (tty):

| Source | It can see | It cannot see |
|---|---|---|
| **Process scan** (asks macOS what is running, using `ps` and `lsof`) | Everything running right now in every terminal: servers, queue workers, agents like `claude`, tests, `curl`. Works in IDE terminals and in terminals that were already open. No hook needed. | Exit codes, when exactly something finished, the exact command typed. |
| **Shell hook** (what we have today) | The exact command, how long it took, its exit code, the moment it finished. | Anything not run through a zsh prompt. |

The scan answers "what is running now". The hook answers "how did it end". Together they give the groups shown in the app:

- **Needs you**: a Claude Code session waiting for an answer.
- **Agents**: `claude`, `codex`, `aider` and similar.
- **Servers and workers**: long-running things, especially anything listening on a port (`npm run dev` on `:3000`).
- **Running**: foreground commands, tests, builds, `curl`.
- **Idle terminals**: a shell waiting at a prompt.
- **Finished**: results, with a clear mark for failures.

We checked on a real Mac that the scan sees dev servers, Claude sessions and idle shells across several terminals, without extra permissions. We have not measured its CPU cost yet.

## Integrations: any tool, not just one

termainder is for everything that runs in a terminal, including the many coding agents (Claude Code, Codex CLI, Gemini CLI, GitHub Copilot CLI, Aider, opencode, Cursor and more). They all have some way to run a command when they finish or need you, but each one configures it differently and passes different data. So there are three ways in:

1. **`termainder notify`**, the universal entry point (built).
2. **Adapters**, one small script per tool that reads the tool's data and calls the shared engine. Claude Code is the only one built so far.
3. **The process scanner**, which recognises known agents by name and shows them under **Agents** with no hook at all (Phase 2).

The full research, with how sure we are about each tool and the rules for adding one, is in [INTEGRATIONS.md](INTEGRATIONS.md). Every adapter is tested against fixtures from the tool's official documentation and then checked live in the real tool before it is called verified.

## Look, sound and brand

These apply to every phase. The goal is a product that feels calm, modern and native to the Mac.

**Look (the window, Phase 4)**
- Minimal. One small window, no clutter, plenty of space. The most important thing ("needs you") is always at the top.
- Native macOS look: system fonts, the translucent window material, rounded corners, and automatic light and dark mode. The user's accent color is respected.
- Color is never the only signal. Every state also has a shape or icon, so it works for color-blind users.
- Quiet motion: small, smooth transitions, and none at all if the user has "Reduce motion" on.
- Fully usable from the keyboard and with VoiceOver.
- Designed as a picture first (a clickable mock-up that you approve), then built.

**Sound**
- A small set of short, distinct sounds: one for finished, one for failed, one for "needs you". You should know which it was without looking.
- The sounds are **our own**, created by us so there are no licensing questions. Apple's system sounds stay available as a fallback and are never copied into the repo.
- `termainder setup` installs them into `~/Library/Sounds` so macOS can play them by name. (We still need to confirm this works with `osascript`.)
- Volume stays at the system level. Mute and quiet hours are a setting.

**Notifications**
- Until the app exists (Phases 1 to 3), notifications come from `osascript` and carry Script Editor's icon and no buttons. This is a macOS limit, and we say so in the docs. We improve the text and sounds instead.
- From Phase 4 the app sends its **own** notifications: the termainder icon, a clear title, and **Jump** and **Stop** buttons. Related notifications are grouped so they do not pile up.
- An app cannot force the "stay on screen" style. That is a macOS setting. The first-run checklist walks the user to it.

**Brand and logo**
- An original logo and wordmark, drawn by us as a plain vector file (`assets/`), so it can be changed and reused freely. No stock art and no third-party symbols in it.
- A simple mark that works small: in the menu bar (a single-color template image that adapts to light and dark), as the app icon, and as the GitHub social preview.
- Free tools only: the vector file is the source, and macOS's built-in tools make the icon sizes.

## Phase 0: Notifier core (done)

- [x] Scaffold, CI, license, `make test` and `make lint`.
- [x] Decision engine, notification backends, focus detection.
- [x] zsh plugin, Claude Code hook, `termainder test`, `termainder doctor`, `install.sh`.
- [x] Repo standards (contributing, security, templates, changelog).

## Phase 1: Reliable notifier (v0.1.0)

**Goal:** a stranger can install it, hear a sound, see a banner that stays, and not leak a password from a command line.

- [x] **Notify from anything.** `termainder notify` for any script, tool or agent, so termainder is not tied to zsh or to Claude Code.
- [x] **Never hide when unsure.** A notification is only hidden when we can prove you are in the pane that ran the command (Terminal.app and iTerm2). Every other terminal and editor terminal always notifies; `TERMAINDER_FOCUS=app` opts into the old app-level rule. Exact support for more terminals (WezTerm and kitty have scripting APIs) and a VS Code extension are later work.
- [x] **Sounds.** A default sound, and a different sound for finished, failed and "needs you" (`TERMAINDER_SOUND_DONE`, `_FAIL`, `_ATTENTION`). Empty turns a sound off. First with Apple's system sounds by name.
- [x] **Our own sound set.** Three short original sounds, generated by a script in the repo so we own them. `install.sh` copies them to `~/Library/Sounds`. System sounds remain the fallback.
- [x] **Logo.** Chosen: a status ring around a `>_` prompt. Light, dark and single-color menu bar versions and a GitHub social preview image are in `assets/`, and the README has the header. Still to do by hand: upload `assets/social-preview.png` in the repo's Settings. Deferred: a wordmark as outlined paths, the app icon and the `.icns` file (Phase 4).
- [x] **Private banners.** Show only the program name by default, not the full command (it can contain secrets). `TERMAINDER_SHOW_COMMAND=1` shows everything.
- [x] **Installer safety.** Refuse to overwrite a `termainder` file that is not ours. Document moving the folder.
- [x] **macOS settings, documented.** Script Editor must be set to Persistent alerts with sound on. `doctor` mentions this and the "control Terminal" permission prompt.
- [x] **Docs match reality.** Fix the architecture doc and the stale hook comment. Full README: quickstart, how it works, FAQ, troubleshooting.
- [x] **CI hardening.** `permissions: contents: read` in the workflow.
- [x] **Release.** Version `0.1.0`, CHANGELOG, tag, GitHub release. Published 2026-12-16.
- [ ] **Open source basics.** A "not affiliated with Anthropic or Apple" line in the README. A trademark search for the name `termainder` (not done yet; not a legal clearance).

**Done when:** CI is green, the README alone gets a new user to a working banner with sound, and the release is tagged.

## Phase 2: See everything (v0.2.0, done)

**Goal:** `termainder status` lists everything running in every terminal on this Mac, and `termainder stop` can end one safely. No window yet.

- [x] **Session store.** The zsh plugin writes one small record per finished command (finish time, duration, exit code, terminal, project and the redacted **title only**, not the command) under `~/Library/Application Support/termainder/`, readable only by you, and `termainder status` shows them as the Finished group. Nothing leaves the Mac. Claude and other agent adapters will add their own entries when they are built.
- [x] **Process scanner.** Parse `ps` and `lsof` output into sessions: terminal, foreground command, idle or running, how long, listening port, which app (from `TERM_PROGRAM`). Tested with saved sample output, so tests never need a live Mac.
- [x] **Classifier.** Sort sessions into the groups above. Long-running or listening processes count as servers and workers.
- [x] **`termainder status`** with a readable table and `--json` (the app will use the JSON).
- [x] **Safe `termainder stop`.** Acts only on processes the scan shows right now (a stricter reading of "recorded", since the scan is the record). Checks the process is still the same command (PIDs get reused) before sending anything. Sends Ctrl-C first and offers a force kill only as a second step.
- [x] **Redaction.** Hide secret-looking parts of command lines (tokens, passwords, `Authorization` headers) before anything is stored or shown. Built as a pure filter, best effort: it cannot catch a bare positional secret. See [REDACTION.md](REDACTION.md).
- [x] **Agent registry.** A list of known coding agents by process name (`claude`, `codex`, `gemini`, `aider`, `opencode`, `cursor-agent`, `copilot` and others) so the scanner shows them under **Agents**, and notices when one ends, with no hook installed. The list is easy to extend. See [INTEGRATIONS.md](INTEGRATIONS.md).
- [x] **Per-process details.** For every session: CPU and memory (from `ps`), the working folder and project name, and which terminal app it is in. Shown in the expanded row of the window.
- [x] **Who holds this port.** `termainder port <number>` (and `--json`): the holder, what started it, its terminal and project, found with `lsof` for your own processes plus a connect check so a listener that is not yours is never reported as free. Port chips already appear beside servers in `status`. (The window's "could not start" card is only a guess; see the spec.)
- [x] **Shared config file.** Settings live in `${XDG_CONFIG_HOME:-~/.config}/termainder/config`, which the shell code and the app both read, so the window can change them. Precedence: environment variable, then config file, then default. The shell reads it **as data, never `source`d**, accepts only known keys and validates values, and ignores a file that others can write. Sessions and history are kept separately in `~/Library/Application Support/termainder/`.
- [x] **Event notifications from the scan.** `termainder watch` (run by hand for now): a pure step function (`lib/watch.awk`) decides, a thin loop (`lib/watch.zsh`) gathers facts and sends banners. Starting it at login is `termainder setup --watch` (a LaunchAgent, done in Phase 3); the Phase 4 app will use process-exit events instead of polling.

**Done when (met 2026-12-17):** on your Mac, `status` correctly shows at least three terminals including a VS Code terminal and a Claude session, `stop` ends a test process and refuses to touch a stale PID, and the scan's CPU use is measured and written down.

**Slice 1 is built** (scanner, classifier, `status`, agent registry, per-process details; scan cost measured, see the spec). **Decided:** the seven design questions are settled; see [Decisions](design/WINDOW_SPEC.md#decisions). A server is anything listening on a port, a worker matches a short default list or is pinned by the user, and there is no time-based rule.

## Phase 3: Easy install (v0.3)

**Goal:** any Mac user who lives in a terminal installs it with two commands and can undo it completely.

- [x] **`termainder setup`.** Shows each change before making it, and keeps backups. It adds the zsh line, merges the Claude Code hooks into `~/.claude/settings.json` without disturbing your other settings (using only tools that ship with macOS), sends a test notification, and explains any macOS permission that blocks it.
- [x] **`termainder setup --undo`** removes exactly what setup added.
- [x] **`watch` at login.** `termainder setup --watch` installs a LaunchAgent that runs `termainder watch` at login and restarts it on a crash. Opt-in, because it keeps a background process running; `--undo` removes it. Tested with `launchctl` stubbed; the load itself still needs a live check on a real Mac.
- [~] **Homebrew formula in our own tap (built, not published).** `packaging/homebrew/make-formula` generates the formula for a release, and the install layout is tested in a fake Homebrew prefix; publishing needs the tap repository and a tagged release, see `packaging/homebrew/README.md`. A real `brew install` has not been run yet. Original plan: `brew tap AswathSivan/termainder` then `brew install termainder`. It builds from source on the user's Mac, so it needs no paid Apple account and shows no "unidentified developer" warning.
- [ ] **Integrations for other agent CLIs.** For each tool in [INTEGRATIONS.md](INTEGRATIONS.md) (Aider, Codex CLI, Gemini CLI, GitHub Copilot CLI): read the official documentation, write the adapter test first from a fixture in that documentation, build the adapter, and mark the tool verified only after a live run. Aider may need only a one-line command and no adapter, to be confirmed against its documentation and a live run.
- [ ] **`termainder setup` offers each integration.** It asks which tools you use, shows the exact change to that tool's config, keeps a backup, and `--undo` removes it. A tool that is not installed is skipped.
- [x] **Bigger `doctor`.** Checks the command on `PATH`, the `.zshrc` line (and an older `install.sh` line), the Claude Code hooks (all three events, and that the hook file exists), and the sounds, and prints the fix for anything wrong. Problems are warnings, not failures, so the exit code still only reflects missing tools. It also reports whether the `watch` LaunchAgent is installed and running.
- [ ] **Test on a clean Mac** (a fresh user account or a free macOS virtual machine).

**Done when:** on a clean macOS account, two commands give a working setup in under five minutes, and `--undo` leaves no trace. Each supported agent CLI has an adapter with passing tests, and has been checked live in the real tool, or is clearly marked unverified.

**Why not a downloadable app:** a download with no warning needs Apple's paid developer account ($99 a year). We chose the free route. If the project is ever funded, a signed download can be added.

## Phase 4: The app (v0.4)

**Goal:** a menu bar window, like a small control panel, that shows and manages everything from Phase 2.

- [x] **Design first.** Approved 2026-12-16: the mock-up is [design/window-mockup.html](design/window-mockup.html), and the data it needs is in [design/WINDOW_SPEC.md](design/WINDOW_SPEC.md). A clickable mock-up of the window, in light and dark, reviewed by you before any Swift is written. It follows the principles in "Look, sound and brand". Our own look and our own icon (we do not copy other apps).
- [ ] **Window features, as approved in the mock-up.** Menu bar item with **Counts** as the default (Icon and Text are options) and a status-aware icon (spins while something runs, amber when something needs you, red after a failure). Row detail with the redacted command, folder, PID, CPU and memory. Bulk actions (Stop all servers, Clear finished). Group by state or by project. Mute presets (1 hour, until tomorrow, until turned back on). Re-remind when something needs you. A **settings page inside the window**: notifications, sounds, reminders, menu bar, connected tools, open at login, uninstall. Port helper: the lookup is reliable, the "could not start" card is a heuristic and is worded as "possible". **Keyboard navigation is left out of v0.4 on purpose.**
- [ ] **Branded notifications.** The app sends its own notifications with the termainder icon and Jump and Stop buttons, grouped per terminal. We must first confirm that a locally built app can send them without a paid signing account.
- [ ] **App icon and menu bar icon** from the logo: the full-color icon, and a single-color template version for the menu bar.
- [ ] **Read-only window.** A SwiftUI menu bar popover that shows the live groups using `termainder status --json`. One small icon with a count, so it does not get lost in a crowded menu bar or behind the notch.
- [ ] **Actions.** Stop, Jump to the tab (exact tab in Terminal.app and iTerm2; bring the app to the front for IDE terminals), Dismiss, Mute for an hour.
- [ ] **Settings in the app.** Sounds per event, the notification threshold, the ignore list, what to hide. No file editing.
- [ ] **First-run checklist.** One row per thing set up, with a fix button for anything that failed.
- [ ] **Starts at login** (macOS's built-in login item), and a clean uninstall.
- [ ] **Swift test and style rules** added to `CLAUDE.md` before the first line of Swift.
- [ ] Needs **macOS 13 or later**, built for both Apple Silicon and Intel.

**Done when:** a new user installs from Homebrew, finishes the first-run checklist, and manages a real mix of terminals (a server, an agent, a test run, an IDE terminal) from the window.

**Risks:** newer macOS versions change menu bar behavior, the "control Terminal" permission prompt confuses users, and the Swift side is new to this project. We will build a small prototype early to find problems before committing to the full app.

## Phase 5: More of the Mac (v0.5 and later)

- [ ] bash and fish support.
- [ ] tmux and ssh awareness (today we would only see "tmux" or "ssh", not the jobs inside).
- [ ] Jump to the exact tab in more terminals.
- [ ] Docker containers.
- [ ] More agent CLIs (opencode, Cursor and others), each added only after its official documentation is read. An adapter template and a short guide so contributors can add a tool.
- [ ] A signed, downloadable app, only if funding ever pays for the Apple account.

## What we will not do

- Show or kill *every process on the Mac*. That is a different product (Activity Monitor), and a kill button on arbitrary processes is dangerous.
- See inside remote machines, or GUI apps that do not run in a terminal.
- Collect any data. No network calls and no telemetry, ever. This will be written in `SECURITY.md`.
- Read what a terminal prints. macOS does not allow one program to read another terminal's output, so anything that needs it (such as why a command failed) is a guess at best.

## Open source and legal checklist

- [x] MIT license. No third-party runtime code.
- [x] README disclaimer: not affiliated with or endorsed by Anthropic, Apple, or the terminals named.
- [ ] Name search for `termainder` (US and international trademark databases).
- [ ] Our own logo, app icon and artwork, drawn from scratch. Check Apple's SF Symbols license before using any symbol in a logo or icon (inside the app's own screens is fine).
- [x] Our own sounds, generated by a script in the repo. Apple's system sounds are used by name only, never copied into the repo.
- [ ] Decide how the logo itself is licensed (the code is MIT; a logo is often kept more restricted so others cannot pass off a fork as the original).
- [x] `SECURITY.md` states what termainder keeps on your Mac: titles only, local, owner-only permissions, redacted, short-lived, and how to turn it off.
- [ ] Community basics: issue labels, "good first issue" tags, contribution guide (done), code of conduct (done).

## Defaults

| Setting | Default |
|---|---|
| `TERMAINDER_THRESHOLD` | 10 seconds |
| `TERMAINDER_IGNORE` | `vim less ssh top` |
| `TERMAINDER_SOUND_DONE` | own sound, `Glass` if not installed |
| `TERMAINDER_SOUND_FAIL` | own sound, `Basso` if not installed |
| `TERMAINDER_SOUND_ATTENTION` | own sound, `Ping` if not installed |
| `TERMAINDER_SOUND` | unset (one sound for all events) |
| `TERMAINDER_SHOW_COMMAND` | off (banner shows the program name only) |
| `TERMAINDER_BACKEND` | `osascript` |
| `TERMAINDER_ALWAYS` | off (skip when you are in the pane that ran the command) |
| `TERMAINDER_FOCUS` | unset (only Terminal.app and iTerm2 can be quiet; `app` = quiet whenever a terminal app is in front) |
