# Contributing

Thanks for helping. This project follows the [Code of Conduct](CODE_OF_CONDUCT.md).

## Setup

You need macOS, [bats-core](https://github.com/bats-core/bats-core) and [shellcheck](https://www.shellcheck.net/):

```sh
brew install bats-core shellcheck
make lint
make test
```

Both must pass before a change is ready.

## How we work

- **Test first.** Write a failing test, make it pass with the simplest change, then refactor. Keep the tests and the code they cover in the same commit.
- **Keep logic pure.** Decisions live in `lib/decision.zsh` with no macOS calls. Anything that touches macOS (`osascript`, `lsappinfo`) stays behind a thin adapter, and tests stub those tools. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
- **Never interpolate untrusted text** into AppleScript or a shell string. Pass it as an argument.
- **Update the docs** (`README.md`, `docs/`) when behavior or configuration changes, and add a line to `CHANGELOG.md` under Unreleased.

## Commits and pull requests

- Use [Conventional Commits](https://www.conventionalcommits.org/): `feat:`, `fix:`, `docs:`, `test:`, `chore:`.
- Keep a pull request to one change. Say what it does and how you tested it.
- Versions follow [SemVer](https://semver.org/).

## Adding a terminal

Focus detection has one adapter per terminal in `lib/focus.zsh`. A terminal without one still works at app level. To add tab-level detection, add a case to `_selected_tty` and a test in `test/unit/focus.bats`.
