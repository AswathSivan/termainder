#!/usr/bin/env bats
# Redaction: secret-looking parts of a command line become [redacted].
# Fake credentials are built at run time, so no token-shaped literal sits in the repo.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  AWK="$ROOT/lib/redact.awk"
  # shellcheck source=lib/redact.zsh
  source "$ROOT/lib/redact.zsh"
}

rep() { local i out=""; for ((i = 0; i < $2; i++)); do out="$out$1"; done; printf '%s' "$out"; }
r() { printf '%s\n' "$1" | awk -f "$AWK"; }

# A secret must be gone from the output, and the rest must still be there.
gone() { [[ "$2" != *"$1"* ]] || { echo "LEAKED '$1' in: $2"; return 1; }; }

# --- things that must be redacted -------------------------------------------------

@test "an Authorization header, quoted (as typed) and unquoted (as ps shows it)" {
  [ "$(r 'curl -H "Authorization: Bearer abc123SECRET" https://api.example.com')" = 'curl -H "Authorization: [redacted]" https://api.example.com' ]
  [ "$(r 'curl -H Authorization: Bearer abc123SECRET https://api.example.com')" = 'curl -H Authorization: [redacted] https://api.example.com' ]
  [ "$(r 'curl -H "authorization: basic dXNlcjpwYXNz" https://x')" = 'curl -H "authorization: [redacted]" https://x' ]
}

@test "API key and cookie headers" {
  [ "$(r 'curl -H "X-Api-Key: k123SECRET" https://x')" = 'curl -H "X-Api-Key: [redacted]" https://x' ]
  [ "$(r 'curl -H "Cookie: sid=abc123SECRET; theme=dark" https://x')" = 'curl -H "Cookie: [redacted]" https://x' ]
}

@test "secret-named flags, with an equals sign or a separate value" {
  [ "$(r 'tool --token=abc123SECRET --verbose')" = 'tool --token=[redacted] --verbose' ]
  [ "$(r 'tool --token abc123SECRET --verbose')" = 'tool --token [redacted] --verbose' ]
  [ "$(r 'tool --password hunter2 run')" = 'tool --password [redacted] run' ]
  [ "$(r 'tool --client-secret hunter2')" = 'tool --client-secret [redacted]' ]
}

@test "a quoted value with spaces is redacted whole" {
  out="$(r 'tool --password "hunter 2 is bad" run')"
  [ "$out" = 'tool --password [redacted] run' ]
  out="$(r "tool --password='hunter 2 is bad' run")"
  [ "$out" = 'tool --password=[redacted] run' ]
}

@test "secret-named assignments, in any case, including env prefixes and export" {
  [ "$(r 'TOKEN=abc123SECRET npm test')" = 'TOKEN=[redacted] npm test' ]
  [ "$(r 'export API_KEY=abc123SECRET')" = 'export API_KEY=[redacted]' ]
  [ "$(r 'GITHUB_TOKEN=abc123SECRET DB_PASSWORD=hunter2 make deploy')" = 'GITHUB_TOKEN=[redacted] DB_PASSWORD=[redacted] make deploy' ]
  [ "$(r 'aws_secret_access_key=abc123SECRET aws s3 ls')" = 'aws_secret_access_key=[redacted] aws s3 ls' ]
  [ "$(r 'Password=hunter2 run')" = 'Password=[redacted] run' ]
  [ "$(r 'DB_PASS=hunter2 run')" = 'DB_PASS=[redacted] run' ]
}

@test "secrets inside a connection string or a query string" {
  [ "$(r 'tool "Server=db;User=bob;Password=hunter2;Port=1"')" = 'tool "Server=db;User=bob;Password=[redacted];Port=1"' ]
  [ "$(r 'curl "https://x.example.com/a?user=bob&token=abc123SECRET&page=2"')" = 'curl "https://x.example.com/a?user=bob&token=[redacted]&page=2"' ]
  [ "$(r "curl -d 'password=hunter2&user=bob' https://x")" = "curl -d 'password=[redacted]&user=bob' https://x" ]
}

@test "credentials inside a URL" {
  [ "$(r 'git clone https://bob:hunter2@github.com/o/r.git')" = 'git clone https://[redacted]@github.com/o/r.git' ]
  [ "$(r 'git clone https://abc123SECRET@github.com/o/r.git')" = 'git clone https://[redacted]@github.com/o/r.git' ]
  [ "$(r 'psql postgres://bob:hunter2@db:5432/app')" = 'psql postgres://[redacted]@db:5432/app' ]
}

@test "well-known token shapes are redacted wherever they appear" {
  ghp="ghp_$(rep a 36)"; sk="sk-ant-api03-$(rep B 40)"; aws="AKIA$(rep Q 16)"
  slack="xoxb-$(rep 1 12)-$(rep 2 13)-$(rep c 24)"; jwt="eyJ$(rep a 20).eyJ$(rep b 20).$(rep c 30)"
  for t in "$ghp" "$sk" "$aws" "$slack" "$jwt"; do
    out="$(r "echo $t and more")"
    gone "$t" "$out"
    [ "$out" = 'echo [redacted] and more' ]
  done
  out="$(r "git push https://x-access-token:$ghp@github.com/o/r.git")"
  gone "$ghp" "$out"
}

@test "mysql family: -pPASSWORD attached" {
  [ "$(r 'mysql -u root -phunter2 appdb')" = 'mysql -u root -p[redacted] appdb' ]
  [ "$(r 'mysqldump -pabc123SECRET appdb')" = 'mysqldump -p[redacted] appdb' ]
}

@test "sshpass -p, docker login -p, redis-cli -a" {
  [ "$(r 'sshpass -p hunter2 ssh bob@host')" = 'sshpass -p [redacted] ssh bob@host' ]
  [ "$(r 'docker login -u bob -p hunter2 registry.example.com')" = 'docker login -u bob -p [redacted] registry.example.com' ]
  [ "$(r 'redis-cli -a hunter2 ping')" = 'redis-cli -a [redacted] ping' ]
}

@test "gpg --passphrase and ssh-keygen -N" {
  out="$(r 'gpg --batch --passphrase hunter2 -d f.gpg')"
  [ "$out" = 'gpg --batch --passphrase [redacted] -d f.gpg' ]
  out="$(r 'ssh-keygen -t ed25519 -N hunter2 -f key')"
  [ "$out" = 'ssh-keygen -t ed25519 -N [redacted] -f key' ]
}

@test "other flags that merely start the same way are not touched" {
  [ "$(r 'gpg --passphrase-file ./pw.txt -d f.gpg')" = 'gpg --passphrase-file ./pw.txt -d f.gpg' ]
  [ "$(r 'ssh-keygen -t ed25519 -f key')" = 'ssh-keygen -t ed25519 -f key' ]
}

@test "KNOWN LIMIT: a secret given as a bare positional argument is not recognised" {
  # No rule can tell these words from ordinary arguments. This test records the limit
  # so nobody mistakes the redactor for complete; if it ever improves, change the test.
  [ "$(r 'mycli login hunter2')" = 'mycli login hunter2' ]
  [ "$(r 'aws configure set aws_secret_access_key hunter2')" = 'aws configure set aws_secret_access_key hunter2' ]
}

@test "curl -u keeps the user name and hides the password" {
  [ "$(r 'curl -u admin:hunter2 https://x')" = 'curl -u admin:[redacted] https://x' ]
  [ "$(r 'curl --user admin:hunter2 https://x')" = 'curl --user admin:[redacted] https://x' ]
}

@test "JSON bodies with secret-named keys" {
  [ "$(r "curl -d '{\"user\":\"bob\",\"password\":\"hunter2\"}' https://x")" = "curl -d '{\"user\":\"bob\",\"password\":\"[redacted]\"}' https://x" ]
  [ "$(r "curl -d '{\"api_key\": \"abc123SECRET\"}' https://x")" = "curl -d '{\"api_key\": \"[redacted]\"}' https://x" ]
}

@test "openssl pass: values" {
  [ "$(r 'openssl enc -aes256 -pass pass:hunter2 -in a')" = 'openssl enc -aes256 -pass pass:[redacted] -in a' ]
}

@test "several secrets in one line are all redacted, and no secret survives" {
  out="$(r 'DB_PASSWORD=hunter2 curl -H "Authorization: Bearer abc123SECRET" -u bob:pw9 --token t0k3nSECRET https://u:p4ss@x.example.com')"
  gone hunter2 "$out"; gone abc123SECRET "$out"; gone pw9 "$out"; gone t0k3nSECRET "$out"; gone p4ss "$out"
}

# --- things that must NOT change ------------------------------------------------------

@test "ordinary commands are left exactly as they are" {
  for c in 'git commit -m "fix auth bug"' 'git log --author=bob' 'ls -p' 'find . -print' 'sort --key=2 file' \
           'docker run -p 8080:80 nginx' 'ssh -p 2222 host' 'mkdir -p a/b' 'npm run dev' 'echo hello' 'make build' \
           'kubectl get pods' 'curl -k https://example.com' 'pip install requests' 'export PATH=/usr/bin:$PATH' \
           'git push -u origin main' 'SSH_AUTH_SOCK=/tmp/agent.sock ssh host' 'git log --pretty=format:"%h %an" --author=bob' 'git clone ssh://git@github.com/o/r.git' 'git clone git@github.com:o/r.git' 'cat ~/.ssh/id_rsa.pub' 'cd /tmp && ls' 'grep -r "token" src' 'curl -u admin https://x'; do
    [ "$(r "$c")" = "$c" ] || { echo "changed: $c -> $(r "$c")"; return 1; }
  done
}

@test "a 40-character git SHA is not mistaken for a secret" {
  sha="$(rep a 20)$(rep 5 20)"
  [ "$(r "git checkout $sha")" = "git checkout $sha" ]
}

@test "the word 'token' or 'password' in a message or path is not a secret by itself" {
  [ "$(r 'git commit -m "rotate the token and the password policy"')" = 'git commit -m "rotate the token and the password policy"' ]
  [ "$(r 'cat docs/password-policy.md')" = 'cat docs/password-policy.md' ]
}

# --- properties --------------------------------------------------------------------------

@test "redaction is idempotent" {
  for c in 'TOKEN=abc123SECRET npm test' 'curl -H "Authorization: Bearer x1y2z3" https://u:p@h' 'mysql -phunter2 db'; do
    once="$(r "$c")"
    [ "$(r "$once")" = "$once" ] || { echo "not idempotent: $c"; return 1; }
  done
}

@test "an empty line stays empty, and so does blank input" {
  [ -z "$(r '')" ]
  [ -z "$(printf '' | awk -f "$AWK")" ]
}

@test "a very long line is handled quickly" {
  long="$(rep 'a=1 ' 5000) TOKEN=abc123SECRET"
  start=$SECONDS
  out="$(r "$long")"
  [ $((SECONDS - start)) -lt 5 ]
  gone abc123SECRET "$out"
}

@test "each input line is redacted on its own" {
  out="$(printf 'TOKEN=abc123SECRET a\nplain b\n' | awk -f "$AWK")"
  [ "$out" = "TOKEN=[redacted] a
plain b" ]
}

@test "redact_command is the shell entry point and takes the lib folder" {
  [ "$(redact_command "$ROOT/lib" 'TOKEN=abc123SECRET npm test')" = 'TOKEN=[redacted] npm test' ]
}
