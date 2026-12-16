.PHONY: test lint

# shellcheck cannot parse zsh-only syntax, so the plugin gets a `zsh -n` syntax check instead.
SHELL_FILES := $(shell find bin lib integrations install.sh -type f 2>/dev/null)
PLUGIN_FILES := $(shell find plugin -type f 2>/dev/null)

test:
	bats --recursive test

lint:
	@if [ -n "$(SHELL_FILES)" ]; then shellcheck --shell=bash $(SHELL_FILES); fi
	@for f in $(PLUGIN_FILES); do zsh -n "$$f" || exit 1; done
