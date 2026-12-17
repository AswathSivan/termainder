# Claude Code integration

termainder can notify you when Claude Code finishes a response, or when it is waiting on you (a permission prompt, for example), but only when you are away from the terminal.

Claude Code runs as one long command, so the zsh plugin cannot see individual responses. This integration uses Claude Code's own hooks instead.

## Setup

Run `termainder setup`. It adds the hooks below to `~/.claude/settings.json` for you, keeps your other hooks and settings, backs the file up first, and `termainder setup --undo` removes exactly those entries again. See the [README](../README.md#termainder-setup).

To do it by hand instead, add this to `~/.claude/settings.json`, replacing `/path/to/termainder` with where you cloned it:

```json
{
  "hooks": {
    "UserPromptSubmit": [
      { "hooks": [{ "type": "command", "command": "/path/to/termainder/integrations/claude-code/termainder-hook" }] }
    ],
    "Stop": [
      { "hooks": [{ "type": "command", "command": "/path/to/termainder/integrations/claude-code/termainder-hook" }] }
    ],
    "Notification": [
      { "hooks": [{ "type": "command", "command": "/path/to/termainder/integrations/claude-code/termainder-hook" }] }
    ]
  }
}
```

If you already have hooks for these events, add the entry to the existing list.

## How it works

| Event | What termainder does |
|---|---|
| `UserPromptSubmit` | Records the start time for the session. |
| `Stop` | Notifies "Claude Code finished" with the project name and how long the response took, if it took at least `TERMAINDER_THRESHOLD` seconds and you are away. |
| `Notification` | Notifies right away with Claude's message, if you are away. The duration threshold does not apply. |

The same settings as the zsh plugin apply: `TERMAINDER_THRESHOLD`, `TERMAINDER_ALWAYS`, `TERMAINDER_BACKEND` and the sound variables (see the [README](../README.md#configuration)). A finished response plays the "done" sound, and "needs you" plays the "attention" sound. Set them in the environment Claude Code starts from.

The hook always exits 0, so it can never block or fail a Claude Code session. It needs no extra tools: it parses JSON with `plutil`, which ships with macOS.

## Limits

- Install it by path, not by symlink. The script finds its `lib/` directory relative to its own location. `termainder setup` writes a path that is stable across Homebrew upgrades.
- The terminal tab is found from Claude Code's parent process. If that fails, focus detection falls back to the frontmost app.
