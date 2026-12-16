# Redaction

Before termainder stores or shows a full command line, it replaces anything that looks like a secret with `[redacted]`. The work is done by [`lib/redact.awk`](../lib/redact.awk), a pure text filter: one line in, one line out. `redact_command <libdir> <command>` in [`lib/redact.zsh`](../lib/redact.zsh) is the shell entry point.

**Redaction is best effort. It is not a guarantee.** Read [What it cannot catch](#what-it-cannot-catch) before relying on it.

## What it catches

| Kind | Example | Result |
|---|---|---|
| Authorization, API key and cookie headers | `-H "Authorization: Bearer abc"` | `-H "Authorization: [redacted]"` |
| Secret-named assignments and flags | `TOKEN=abc`, `--password=abc`, `DB_PASS=abc` | `TOKEN=[redacted]` |
| Secret-named flags with a separate value | `--token abc`, `--passphrase abc` | `--token [redacted]` |
| Secrets in connection or query strings | `Password=abc;Port=1`, `?token=abc&page=2` | `Password=[redacted];Port=1` |
| Credentials in a URL | `https://bob:pw@host`, `https://TOKEN@host` | `https://[redacted]@host` |
| Well-known token shapes | GitHub (`ghp_…`), Anthropic and OpenAI (`sk-…`), AWS (`AKIA…`), Slack, Google, GitLab, npm, JWT | `[redacted]` |
| Tool-specific forms | `mysql -pabc`, `sshpass -p abc`, `docker login -p abc`, `redis-cli -a abc`, `curl -u bob:abc`, `ssh-keygen -N abc`, `openssl -pass pass:abc` | the secret part only |
| JSON bodies | `{"password":"abc"}` | `{"password":"[redacted]"}` |

A name counts as secret when it contains `secret`, `token`, `password`, `passwd`, `passphrase`, `credential`, `apikey`, `api_key`, an access, private or signing key, a `pass` or `auth` segment, or ends in `_key`. Matching ignores case for names and headers, and is exact for flags, because `-N` and `-n` are different options.

## What it leaves alone

Ordinary commands come out unchanged, and tests protect that as hard as the secret cases. For example: `git commit -m "fix auth bug"`, `git log --author=bob`, `docker run -p 8080:80`, `ssh -p 2222`, `find . -print`, `sort --key=2`, a 40-character git SHA, `ssh://git@github.com/…`, and `SSH_AUTH_SOCK=…`.

## What it cannot catch

- **A secret given as a bare positional argument.** `mycli login hunter2` and `aws configure set aws_secret_access_key hunter2` look like any other arguments, and no rule can tell them apart. A test records this limit.
- **`name: value` in free text**, such as `echo "password: hunter2"`.
- **Secrets that are not in any known shape or name.**
- **Anything the program prints.** macOS does not let one program read another terminal's output, so termainder never sees it.

Because of these limits, termainder also keeps the amount of command text it handles small: a notification shows only the program name, a row title is the program plus up to two plain words and stops at the first flag or value, and stored history is short-lived and private (see the [window spec](design/WINDOW_SPEC.md#decisions)).

## Adding a rule

1. Write the failing test first in `test/unit/redact.bats`: one case that must be redacted, and the nearest ordinary command that must **not** change.
2. Add the rule to `lib/redact.awk`. Keep it idempotent: redacting twice must give the same result.
3. Build any fake credential in the test **at run time** (see `rep` in the test file). A token-shaped literal in a public repository can trigger GitHub's secret scanning and block pushes.
4. Check with a mutation: break the rule and confirm a test fails.
