# Integrations

termainder is not tied to one tool. Anything that can run a command when it finishes or needs you can reach termainder. This page records how each coding agent and CLI can do that, how sure we are, and the rules for adding one.

**Status of this page:** a research record. Only the Claude Code hook is built. Everything else below is a plan, and it is marked by how well it is confirmed. Read the sources before relying on a row.

## How an integration works

There are three ways in, from simplest to most automatic.

1. **`termainder notify`.** The universal entry point (see the [README](../README.md#notify-from-anything)). A tool that can run a command can call it. No adapter is needed when the tool passes no data we must read.
2. **An adapter.** A small script in `integrations/<tool>/` for a tool that hands over data (JSON on stdin, or an argument) when it calls a command. The adapter reads that data, picks an event (`done`, `fail` or `attention`) and a short message, then calls the shared engine. The Claude Code hook is the first adapter.
3. **The process scanner** (built in Phase 2: `termainder status` and `termainder watch`). It recognises known agents by process name and lists them under **Agents**, and `watch` sends a `Stopped` notification when the process ends. It needs no hook, so it covers tools that have no hook system.

## Status legend

| Mark | Meaning |
|---|---|
| **Built** | The code is in the repo and tested against stubs. |
| **Vendor docs** | The tool's official documentation describes the mechanism. Details of the data it passes are not yet checked by us. |
| **Third-party** | Only a community post or another project describes it. Find the official documentation before building. |
| **Verified live** | Someone ran it in the real tool and got a notification. Nothing is at this level yet. |

## The tools

| Tool | How it can call us | Where it is configured | Status | Next step |
|---|---|---|---|---|
| **Claude Code** | Hooks: `UserPromptSubmit`, `Stop`, `Notification`. JSON on stdin. | `~/.claude/settings.json` | **Built** (see [CLAUDE_CODE.md](CLAUDE_CODE.md)) | Verify live |
| **Aider** | `--notifications-command "<command>"`, run when Aider finishes and waits for input. Its documentation shows plain commands and says nothing about data passed to them. | A command-line flag | **Vendor docs** | Document a one-line command. Confirm whether `--notifications` must also be given. |
| **OpenAI Codex CLI** | A `notify` program that runs on events such as a finished turn or an approval request. | `notify = [...]` in `~/.codex/config.toml` (ignored in a project-local file). Newer versions also have `[[hooks.Stop]]`. | **Vendor docs** for `notify` itself. The data passed, and the hooks, are **third-party**. | Read the official payload description. Likely needs an adapter, because the data is probably appended to the command. |
| **Gemini CLI** | A `Notification` hook that runs a command. JSON on stdin, and the command must print only JSON to stdout. | `~/.gemini/settings.json` (user), `.gemini/settings.json` (project) | **Vendor docs**, but sources disagree on the exact schema | Read the current official reference. Needs an adapter, because of the stdout rule. |
| **GitHub Copilot CLI** | Hook files with `agentStop` and `notification` events. | `~/.copilot/hooks/*.json` or `.github/hooks/*.json` | **Vendor docs** | Read the hook reference for the input and output format. |
| **opencode** | A plugin that reacts to a session going idle. | `~/.config/opencode/plugins/` | **Third-party** | Find opencode's own plugin documentation. |
| **Cursor agent** | Hooks that run on a stop event. | Cursor's hook settings | **Third-party** | Find Cursor's own hook documentation. |
| **Any other tool** | Whatever it offers for "run a command on an event". | Varies | n/a | Follow the rules below. |

### What we can say today

A tool whose documentation shows a plain command, with no data passed to it, may need only one line and no adapter. For example, from Aider's documentation the shape is:

```sh
aider --notifications-command "termainder notify --event attention 'Aider is ready'"
```

This is **not yet confirmed to work.** It follows the form in Aider's docs, but nobody has run it.

For tools that pass **data**, a direct call is not enough. Data sent on stdin is ignored by `termainder notify`, and data appended to the command as an argument would be shown as part of the message. Those tools need an adapter. None exists yet.

## Rules for adding a tool

1. **Read the official documentation first.** Record exactly how the tool calls a command, what data it passes, and what it expects back. Do not copy a snippet from a blog post.
2. **Write the adapter test first.** Use sample input copied from the official documentation as a fixture, with the macOS tools stubbed, as in `test/unit/claude_hook.bats`.
3. **Follow the adapter rules.**
   - Treat the input as untrusted. Never put it in a shell string or AppleScript; pass it as an argument.
   - Produce an event of `done`, `fail` or `attention`, and a message of one short line.
   - Never fail the host tool: exit 0, and print exactly what the tool requires on stdout (nothing, or JSON).
   - Find the terminal with `process_tty`, and use the same away check, sounds and private-banner rules as the rest of termainder.
4. **Verify it live** in the real tool, or ask someone who has it to. Only then change the status to **Verified live**.
5. **Update this page** with the status, the config location and a sample snippet.

## Open questions

- What exactly does Codex CLI pass to its `notify` program, and is it an argument or stdin?
- Does Aider need `--notifications` as well as `--notifications-command`?
- What is the current Gemini CLI `Notification` hook schema, and what must the command print?
- What are the input and output formats of Copilot CLI's `agentStop` and `notification` hooks?
- Do opencode and Cursor have official documentation for running a command on a finished turn?

## Plan

Where this fits in the [roadmap](ROADMAP.md):

- **Phase 2 (done):** the scanner recognises known agents by process name (an agent registry), and `termainder watch` notifies when one ends, with no hook.
- **Phase 3:** adapters for the tools above, and `termainder setup` offering to install each one safely, with a backup and an undo.
- **Phase 5:** opencode, Cursor and any others that are confirmed from official documentation, plus an adapter template for contributors.

## Sources

Research done on 2026-12-16. Where a source is a community post, the table above says so.

- Codex CLI sample configuration: <https://developers.openai.com/codex/config-sample>
- Aider notifications: <https://aider.chat/docs/usage/notifications.html>
- Gemini CLI hooks: <https://geminicli.com/docs/hooks/>
- GitHub Copilot CLI hooks: <https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/use-hooks>
- Cursor agent hook (community example): <https://forum.cursor.com/t/get-notified-on-your-phone-watch-when-your-cursor-agent-finishes/153602>
