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

.PHONY: help install dev dev-stop seed test test-unit test-emulator play-week lint typecheck build deploy-dev seed-reference-dev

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
	@for i in $$(seq 1 30); do curl -s -o /dev/null http://127.0.0.1:$(API_PORT)/healthz && break; sleep 1; done
	@curl -sf -o /dev/null http://127.0.0.1:$(API_PORT)/healthz || { echo "The API did not start. See $(LOCAL)/api.log"; exit 1; }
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

test-emulator: node_modules ## Firestore rules, routes and the full-week run, on fresh emulators
	$(FIREBASE) emulators:exec --only auth,firestore "npm run -s test:emulator"

play-week: node_modules ## Only the scripted full week, with its log lines printed
	$(FIREBASE) emulators:exec --only auth,firestore "PRINT_LOGS=1 node --disable-warning=ExperimentalWarning --test spec/emulator/full-week.spec.ts"

lint: node_modules ## ESLint
	npm run -s lint

typecheck: node_modules ## TypeScript
	npm run -s typecheck

test: lint typecheck test-unit test-emulator ## Everything that must pass before a push

build: node_modules ## Compile to dist/ (what the container runs)
	npm run -s build

# ---- Deploy. Not usable yet: the cloud project does not exist. See docs/deploy.md. ----

deploy-dev: ## Deploy fs-api to the dev project (needs Michael's approval; see docs/deploy.md)
	@test -n "$(PROJECT_DEV)" || { echo "PROJECT_DEV is not set. No cloud project exists yet: read docs/deploy.md."; exit 1; }
	@test -n "$(SERVICE_URL)" || { echo "SERVICE_URL is not set: read docs/deploy.md, step 6."; exit 1; }
	@test "$(CONFIRM)" = "$(PROJECT_DEV)" || { echo "Add CONFIRM=$(PROJECT_DEV) to deploy. This changes a cloud project."; exit 1; }
	gcloud builds submit --project $(PROJECT_DEV) --tag $(REGION)-docker.pkg.dev/$(PROJECT_DEV)/fs/fs-api:$$(git rev-parse --short HEAD) .
	gcloud run deploy fs-api --project $(PROJECT_DEV) --region $(REGION) \
		--image $(REGION)-docker.pkg.dev/$(PROJECT_DEV)/fs/fs-api:$$(git rev-parse --short HEAD) \
		--service-account fs-api@$(PROJECT_DEV).iam.gserviceaccount.com --allow-unauthenticated \
		--set-env-vars RUNTIME_ENV=dev,GCLOUD_PROJECT=$(PROJECT_DEV),INGEST_SOURCE=live,ALLOW_PASSWORD_SIGN_IN=true,SCHEDULER_AUDIENCE=$(SERVICE_URL),SCHEDULER_SERVICE_ACCOUNT=fs-scheduler@$(PROJECT_DEV).iam.gserviceaccount.com \
		--set-secrets MIXPANEL_TOKEN=mixpanel-token:latest
	npx firebase deploy --project $(PROJECT_DEV) --only firestore:rules,firestore:indexes

seed-reference-dev: ## Write the 72 cities and app_config/mobile to the dev project (see docs/deploy.md)
	@test -n "$(PROJECT_DEV)" || { echo "PROJECT_DEV is not set. No cloud project exists yet: read docs/deploy.md."; exit 1; }
	@test "$(CONFIRM)" = "$(PROJECT_DEV)" || { echo "Add CONFIRM=$(PROJECT_DEV). This writes to a cloud project."; exit 1; }
	env -u FIRESTORE_EMULATOR_HOST -u FIREBASE_AUTH_EMULATOR_HOST GCLOUD_PROJECT=$(PROJECT_DEV) npm run -s seed:reference
