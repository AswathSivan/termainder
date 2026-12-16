# Security policy

## Supported versions

Security fixes go to the latest release.

## Reporting a vulnerability

Please do not open a public issue for a security problem.

Report it privately with GitHub's [private vulnerability reporting](https://github.com/AswathSivan/termainder/security/advisories/new). Include what you found, the steps to reproduce it, and the macOS and terminal versions you used.

You can expect an acknowledgement within a week. Once the issue is fixed, it will be disclosed in the release notes, with credit to you if you want it.

## What matters most here

termainder passes text it does not control (command lines, Claude Code messages) to `osascript` and other tools. The rule is that such text is only ever passed as an argument and is never interpolated into AppleScript or a shell string. A way to break that rule is the kind of report we most want.
