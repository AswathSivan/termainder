# termainder setup: the parts that change your files. Written to run under both zsh and bash.

# hooks_merge <settings.json text> <hook path>: the text with termainder's three Claude Code
# hooks added (or updated in place). Prints nothing and fails if the text cannot be used safely.
hooks_merge() {
  osascript -l JavaScript "${TERMAINDER_LIB:-${BASH_SOURCE[0]%/*}}/setup_hooks.js" merge "$1" "$2"
}

# hooks_unmerge <settings.json text>: the text with termainder's hooks removed and nothing else touched.
hooks_unmerge() {
  osascript -l JavaScript "${TERMAINDER_LIB:-${BASH_SOURCE[0]%/*}}/setup_hooks.js" unmerge "$1"
}
