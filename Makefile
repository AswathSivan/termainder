.PHONY: test lint

# shellcheck cannot parse zsh-only syntax, so the plugin gets a `zsh -n` syntax check instead.
# .js, .rb and .md files are not shell, so they are skipped here; their tests cover them.
# awk files get a syntax check too (awk -f runs the program on empty input).
SHELL_FILES := $(shell find bin lib integrations packaging install.sh -type f ! -name '*.awk' ! -name '*.js' ! -name '*.rb' ! -name '*.md' 2>/dev/null)
AWK_FILES := $(shell find lib -type f -name '*.awk' 2>/dev/null)
PLUGIN_FILES := $(shell find plugin -type f 2>/dev/null)

test:
	bats --recursive test

lint:
	@if [ -n "$(SHELL_FILES)" ]; then shellcheck --shell=bash $(SHELL_FILES); fi
	@for f in $(PLUGIN_FILES); do zsh -n "$$f" || exit 1; done
	@for f in $(AWK_FILES); do awk -f "$$f" /dev/null >/dev/null || exit 1; done
