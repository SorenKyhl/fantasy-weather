# The only interface for running, testing and (later) deploying fs-api.
# Local targets use the Firebase emulators with the project id demo-fantasy-snowfall
# and never reach a cloud project. Deploy targets carry the env suffix (-dev).

SHELL := /bin/bash
PROJECT_EMULATOR := demo-fantasy-snowfall
FIREBASE := npx firebase --project $(PROJECT_EMULATOR)
# Not 3000 and not 4317: other work on this machine owns them.
API_PORT ?= 8090
LOCAL := .local
REGION ?= us-central1

export RUNTIME_ENV := emulator
export GCLOUD_PROJECT := $(PROJECT_EMULATOR)
export FIRESTORE_EMULATOR_HOST := 127.0.0.1:8188
export FIREBASE_AUTH_EMULATOR_HOST := 127.0.0.1:9199
export INGEST_SOURCE ?= fixtures
export EVENT_SINK_PATH := $(LOCAL)/mixpanel.jsonl
export PORT := $(API_PORT)
# Only a text on the emulator: the link is made, nothing is sent to that host.
export INVITE_URL_BASE ?= https://fantasy-snowfall-dev.web.app/j/

.PHONY: help install dev dev-stop seed test test-unit test-emulator play-week stress-join lint typecheck build setup-dev deploy-dev sample-dev ios-app-dev debug-account-dev weather-maps-dev hosting-dev pun-key-dev domain-dev

help: ## List the targets
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | sed -E 's/:.*## /\t/'

node_modules: package.json package-lock.json
	npm ci
	@touch node_modules

install: node_modules ## Install the project's packages (nothing machine-wide)

dev: node_modules ## Start emulators + API in the background, then seed Fisher Hall
	@mkdir -p $(LOCAL)
	@if [ -f $(LOCAL)/emulators.pid ] && kill -0 $$(cat $(LOCAL)/emulators.pid) 2>/dev/null; then echo "Already running. Run 'make dev-stop' first."; exit 1; fi
	@nohup $(FIREBASE) emulators:start --only auth,firestore > $(LOCAL)/emulators.log 2>&1 & echo $$! > $(LOCAL)/emulators.pid
	@echo "Waiting for the emulators (log: $(LOCAL)/emulators.log)"
	@for i in $$(seq 1 90); do curl -s -o /dev/null http://$(FIRESTORE_EMULATOR_HOST)/ && curl -s -o /dev/null http://$(FIREBASE_AUTH_EMULATOR_HOST)/ && break; \
		kill -0 $$(cat $(LOCAL)/emulators.pid) 2>/dev/null || { echo "The emulators stopped. See $(LOCAL)/emulators.log"; exit 1; }; sleep 1; done
	@curl -s -o /dev/null http://$(FIRESTORE_EMULATOR_HOST)/ || { echo "The emulators did not start. See $(LOCAL)/emulators.log"; exit 1; }
	@nohup npm run -s start > $(LOCAL)/api.log 2>&1 & echo $$! > $(LOCAL)/api.pid
	@for i in $$(seq 1 30); do curl -s -o /dev/null http://127.0.0.1:$(API_PORT)/health && break; sleep 1; done
	@curl -sf -o /dev/null http://127.0.0.1:$(API_PORT)/health || { echo "The API did not start. See $(LOCAL)/api.log"; exit 1; }
	@set -o pipefail; npm run -s seed | tee -a $(LOCAL)/seed.log | grep -v '^{'
	@echo "Seed log   $(LOCAL)/seed.log"
	@echo "API        http://127.0.0.1:$(API_PORT)   (log: $(LOCAL)/api.log)"
	@echo "Firestore  $(FIRESTORE_EMULATOR_HOST)   Auth  $(FIREBASE_AUTH_EMULATOR_HOST)"
	@echo "Events     $(EVENT_SINK_PATH)"
	@echo "Stop with: make dev-stop"

dev-stop: ## Stop what 'make dev' started, by saved pid
	@for name in api emulators; do f=$(LOCAL)/$$name.pid; \
		if [ -f $$f ]; then pid=$$(cat $$f); kill $$pid 2>/dev/null && echo "Stopped $$name ($$pid)"; : > $$f; fi; done

seed: node_modules ## Seed the sample league on running emulators (safe to repeat)
	npm run -s seed

test-unit: node_modules ## Scoring and rules-of-the-game tests (no emulator)
	npm run -s test:unit

# The tests start their own emulators on their own ports (firebase.test.json), so they
# run while `make dev` is up, here or in another worktree.
TEST_EMULATORS := FIRESTORE_EMULATOR_HOST=127.0.0.1:8288 FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9299 $(FIREBASE) --config firebase.test.json emulators:exec --only auth,firestore

test-emulator: node_modules ## Firestore rules, routes and the full-week run, on fresh emulators
	$(TEST_EMULATORS) "npm run -s test:emulator"

play-week: node_modules ## Only the scripted full week, with its log lines printed
	$(TEST_EMULATORS) "PRINT_LOGS=1 node --disable-warning=ExperimentalWarning --test spec/emulator/full-week.spec.ts"

stress-join: node_modules ## 50 rounds of people racing for the last seats of a league (not part of make test)
	$(TEST_EMULATORS) "node --disable-warning=ExperimentalWarning spec/stress/join-race.ts"

lint: node_modules ## ESLint
	npm run -s lint

typecheck: node_modules ## TypeScript
	npm run -s typecheck

test: lint typecheck test-unit test-emulator ## Everything that must pass before a push

build: node_modules ## Compile to dist/ (what the container runs)
	npm run -s build

# ---- The cloud project (dev). Both targets print their commands and run nothing unless
# RUN=1 CONFIRM=<project id> are added. Read docs/deploy.md first. ----
CLOUD := PROJECT_ID=$(PROJECT_ID) BILLING_ACCOUNT=$(BILLING_ACCOUNT) ACCOUNT=$(ACCOUNT) REGION=$(REGION) scripts/cloud-dev.sh

setup-dev: ## Create the dev project and everything in it, once (dry run unless RUN=1 CONFIRM=<project id>)
	@$(CLOUD) setup

sample-dev: ## Copy the sample league Fisher Hall to the dev project, once (dry run unless RUN=1 CONFIRM=<project id>)
	@$(CLOUD) sample

ios-app-dev: ## Register the iOS app (once) and write its GoogleService-Info.plist to PLIST_OUT (dry run unless RUN=1 CONFIRM=<project id>)
	@PLIST_OUT=$(PLIST_OUT) $(CLOUD) ios-app

debug-account-dev: ## Make or mark the email account EMAIL as ours; a new password goes to PASSWORD_OUT (dry run unless RUN=1 CONFIRM=<project id>)
	@EMAIL=$(EMAIL) PASSWORD_OUT=$(PASSWORD_OUT) $(CLOUD) debug-account

weather-maps-dev: ## Make the weather maps bucket and its 5-minute job in a project set up before them (dry run unless RUN=1 CONFIRM=<project id>)
	@$(CLOUD) weather-maps

hosting-dev: ## Publish the invite link host (backend/hosting) to Firebase Hosting (dry run unless RUN=1 CONFIRM=<project id>)
	@$(CLOUD) hosting

domain-dev: ## Add the custom domain DOMAIN (and REDIRECT_DOMAIN) to the Hosting site and print its DNS records and state (dry run unless RUN=1 CONFIRM=<project id>)
	@DOMAIN=$(DOMAIN) REDIRECT_DOMAIN=$(REDIRECT_DOMAIN) $(CLOUD) domain

pun-key-dev: ## Store the OpenRouter key of OPENROUTER_KEY_FILE as a secret for fs-api (dry run unless RUN=1 CONFIRM=<project id>)
	@OPENROUTER_KEY_FILE=$(OPENROUTER_KEY_FILE) $(CLOUD) pun-key

deploy-dev: ## Release fs-api and the Firestore rules to the dev project (dry run unless RUN=1 CONFIRM=<project id>)
	@$(CLOUD) release
