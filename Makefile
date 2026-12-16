.PHONY: test lint

SHELL_FILES := $(shell find bin lib plugin integrations -type f 2>/dev/null)

test:
	bats --recursive test

lint:
	@if [ -n "$(SHELL_FILES)" ]; then shellcheck --shell=bash $(SHELL_FILES); fi
