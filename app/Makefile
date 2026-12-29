# One command for every check of the app: `make check`.
# `make hooks` makes git run it on each push (see hooks/pre-push).
FLUTTER ?= $(HOME)/fvm/versions/3.50.4/bin/flutter
DART ?= $(dir $(FLUTTER))dart
# The folders that the formatter and the design rules hold to their line.
GAME = lib/game test/game

.PHONY: check format analyze rules test hooks

check: format analyze rules test

# Fails when a file is not in the formatter's own layout.
format:
	$(DART) format --output=none --set-exit-if-changed $(GAME)

# Fails on any finding. lib/game and test/game have strict options of
# their own (analysis_options.yaml in each).
analyze:
	$(FLUTTER) analyze

# The design system's rules, as tests that read the source.
rules:
	$(FLUTTER) test test/game/design_rules_test.dart --reporter failures-only

# Unit, widget and golden tests of the whole app.
test:
	$(FLUTTER) test --reporter failures-only

# For this repository only. All worktrees of the repository share it.
hooks:
	git config core.hooksPath app/hooks
	@echo "git now runs app/hooks/pre-push before each push"
