# termainder redaction: turn a command line into a version safe to store or show.
# Written to run under both zsh and bash. The work is done by redact.awk, which is pure text.

# redact_command <libdir> <command line>: prints the command with secret-looking parts replaced by [redacted].
redact_command() {
  printf '%s\n' "$2" | awk -f "$1/redact.awk"
}
