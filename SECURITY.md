# Security policy

## Supported versions

Security fixes go to the latest release.

## Reporting a vulnerability

Please do not open a public issue for a security problem.

Report it privately with GitHub's [private vulnerability reporting](https://github.com/AswathSivan/termainder/security/advisories/new). Include what you found, the steps to reproduce it, and the macOS and terminal versions you used.

You can expect an acknowledgement within a week. Once the issue is fixed, it will be disclosed in the release notes, with credit to you if you want it.

## What matters most here

termainder passes text it does not control (command lines, Claude Code messages) to `osascript` and other tools. The rule is that such text is only ever passed as an argument and is never interpolated into AppleScript or a shell string. A way to break that rule is the kind of report we most want.

## What `termainder setup` changes

`setup` edits three places and nothing else: one marked line in `~/.zshrc`, termainder's three hook entries in `~/.claude/settings.json`, and three sound files in `~/Library/Sounds`. Only if you pass `--watch` it also writes one LaunchAgent, `~/Library/LaunchAgents/com.termainder.watch.plist`, which runs `termainder watch` as you at login (never as root). The paths in it are XML-escaped. It shows every change as a diff first and asks before writing (or needs `--yes`). It copies the original files to a private backups folder first (mode `0700`, copies `0600`, the last 5 kept), and prunes only folders named like its own backups. It refuses to touch a `settings.json` that is not valid JSON. It never runs the contents of your files, and it passes file text to its JSON step as an argument, not in a shell or AppleScript string. `setup --undo` removes only entries it recognises as its own. It makes no network calls.

## What `termainder stop` can and cannot do

`stop` signals only a process that `termainder status` shows at that moment, that belongs to you and that leads its own process group. It never targets pid 1, itself, or the shell and terminal it runs in. It asks first (or needs `--yes`), checks the start time again just before sending, sends Ctrl-C by default, and escalates only when you add `--force`. The pid is parsed as a number, and no part of it is put in a shell string. See the [README](README.md#stop-something-termainder-stop).

## What termainder keeps on your Mac

- **A short history of finished commands.** For a command that ran long enough to matter, termainder stores the finish time, duration, exit code, terminal, project, and a **title**: the program plus up to two plain words. The title stops at the first flag, assignment, credential or URL, so the value of a flag is never in it. The full command line is **not** stored.
- **Redaction, and its limit.** The title is passed through [redaction](docs/REDACTION.md) before it is written. Redaction is best effort. It cannot catch a secret typed as a bare word right after the program (`mycli login hunter2`): that word is one of the title's two plain words, so it **would be stored** and shown by `termainder status`. Keeping only the title limits the exposure but does not remove it. If you type secrets that way, set `TERMAINDER_HISTORY=0`.
- **Private and local.** The history lives in `~/Library/Application Support/termainder/` (folder mode `0700`, file mode `0600`). termainder makes no network calls and has no telemetry.
- **Short-lived.** The last 50 entries, nothing older than 24 hours, and the file is trimmed to stay small.
- **Your control.** `TERMAINDER_HISTORY=0` stops recording, `termainder history clear` deletes it, and `termainder doctor` warns if the folder can be read by other users.
- **Config file.** termainder reads its config file as data and never runs it, and ignores a file that other users can write.
