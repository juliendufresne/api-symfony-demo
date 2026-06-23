-include ops/docker/.env
-include ops/docker/.env.local
-include .env
-include .env.local
export ADMIN_DATABASE_URL
export DEV_IMAGE
export DB_NAME
export DB_ROLE_ADMIN
export DB_ROLE_ADMIN_PASSWORD
export DB_ROLE_APP
export DB_ROLE_APP_PASSWORD
export DB_SCHEMA

php_env ?= dev

DEV_IMAGE ?= dev-tools
_TTY := $(shell [ -t 0 ] && printf -- '-t')
_DOCKER_DEV_TOOLS_RUN = docker run --rm $(_TTY) -v "$$(pwd):/work" -w /work --user "$$(id -u):$$(id -g)" $(DEV_IMAGE)

COMPOSE_WITH_ENV_FILES := docker compose --env-file ops/docker/.env$(if $(wildcard ops/docker/.env.local), --env-file ops/docker/.env.local,) -f ops/docker/compose.yaml
COMPOSE_RUN            := $(COMPOSE_WITH_ENV_FILES) run --rm --no-deps
COMPOSE_RUN_APP        := $(COMPOSE_RUN) app
COMPOSE_EXEC           := docker compose -f ops/docker/compose.yaml exec
COMPOSE_EXEC_APP       := $(COMPOSE_EXEC) app

comma := ,

_D := \033[2m
_C := \033[36m
_R := \033[0m
log   = printf "$(_D)  $$ %s$(_R)\n" "$(1)"
# highlights command ($2) run inside docker ($1)
log_c = printf "$(_D)  $$ %s$(_R) $(_C)%s$(_R)\n" "$(1)" "$(2)"

.DEFAULT_GOAL := help

##@ ── Project setup ───────────────────────────────────────────────────────────

.PHONY: install
install: ## Set up the project (run once after cloning). Custom domain: make install domain=myapp.localhost
	@dev-tools/bin/install $(domain)

.PHONY: clean
clean: down ## Remove all generated files
	@for dir in var vendor; do if [ -d "$${dir}" ]; then printf 'Removing %s/ … ' "$${dir}"; rm -rf "$${dir}"; printf 'done\n'; fi; done
	@for file in config/jwt/private.pem config/jwt/public.pem ops/docker/.env.local; do if [ -f "$${file}" ]; then printf 'Removing %s … ' "$${file}"; rm -f "$${file}"; printf 'done\n'; fi; done
	@find . -type d -name '__pycache__' -prune -exec rm -rf {} + 2>/dev/null

##@ ── Containers ──────────────────────────────────────────────────────────────

.PHONY: up
up: ## Build image if needed, start Traefik (if needed) and app development server
	@if [ -z "$$(docker ps --filter name=^traefik$$ --filter status=running -q)" ]; then \
		printf 'Starting Traefik…\n'; \
		docker compose -f ops/docker/traefik/compose.yaml up -d; \
	fi
	@$(call log, $(COMPOSE_WITH_ENV_FILES) --profile dev up -d)
	@$(COMPOSE_WITH_ENV_FILES) --profile dev up -d

# Sentinel file recording the last successful container (re)creation.
# Lives under var/ (gitignored) so Make can compare its mtime against the
# compose file, the app Dockerfile and its dev config inputs, and the
# optional .env / .env.local overrides.
UP_ENSURE_STAMP := var/.up-ensure.stamp

# .env files are optional: $(wildcard) drops the ones that do not exist on disk.
UP_ENSURE_DEPS := ops/docker/compose.yaml \
	ops/docker/app/Dockerfile \
	ops/docker/app/conf.d/10-opcache.ini \
	ops/docker/app/conf.d/10-security.ini \
	ops/docker/app/Caddyfile.development \
	$(wildcard ops/docker/.env) \
	$(wildcard ops/docker/.env.local)

.PHONY: up-ensure
up-ensure: $(UP_ENSURE_STAMP) ## Start app containers, recreating them when compose/Dockerfile/env inputs changed
	@if [ -z "$$($(COMPOSE_WITH_ENV_FILES) ps --services --filter status=running 2>/dev/null | grep -x app)" ]; then \
		$(MAKE) --no-print-directory up; \
		touch $(UP_ENSURE_STAMP); \
	fi

$(UP_ENSURE_STAMP): $(UP_ENSURE_DEPS)
	@printf 'Container inputs changed — rebuilding and recreating containers...\n'
	@$(MAKE) --no-print-directory build
	@$(MAKE) --no-print-directory up
	@mkdir -p $(dir $@)
	@touch $@

.PHONY: down
down: ## Stop and remove app containers (Traefik continues running)
	@$(call log, $(COMPOSE_WITH_ENV_FILES) --profile dev down -v)
	@$(COMPOSE_WITH_ENV_FILES) --profile dev down -v

.PHONY: restart
restart: down composer-install up ## Rebuild image, reinstall packages, and recreate containers (use after image changes)

.PHONY: logs
logs: up-ensure ## Stream app container logs
	@$(call log, $(COMPOSE_WITH_ENV_FILES) logs -f app)
	@$(COMPOSE_WITH_ENV_FILES) logs -f app

.PHONY: cert
cert: ## Generate browser-trusted HTTPS certificate
	@$(call log, dev-tools/bin/cert-generate)
	@dev-tools/bin/cert-generate

.PHONY: build
build: ## Build the Docker image
	@$(call log, $(COMPOSE_WITH_ENV_FILES) build)
	@$(COMPOSE_WITH_ENV_FILES) build

##@ ── Dev toolbox ─────────────────────────────────────────────────────────────

.PHONY: tools-build
tools-build: ## Build the dev toolbox image from ops/docker/dev-tools/Dockerfile
	@$(call log, docker build -t $(DEV_IMAGE) -f ops/docker/dev-tools/Dockerfile .)
	@docker build -t $(DEV_IMAGE) -f ops/docker/dev-tools/Dockerfile .

# Sentinel file recording the last successful dev-tools image build.
# Lives under var/ (gitignored) so Make can compare its mtime against the
# Dockerfile and the optional .env / .env.local overrides.
TOOLS_ENSURE_STAMP := var/.tools-ensure.stamp

# .env files are optional: $(wildcard) drops the ones that do not exist on disk.
TOOLS_ENSURE_DEPS := ops/docker/dev-tools/Dockerfile \
	$(wildcard ops/docker/.env) \
	$(wildcard ops/docker/.env.local)

.PHONY: tools-ensure
tools-ensure: $(TOOLS_ENSURE_STAMP) ## Build the dev toolbox image when it is missing or its inputs changed
	@docker image inspect $(DEV_IMAGE) > /dev/null 2>&1 \
		|| { printf 'Image %s not found — building...\n' "$(DEV_IMAGE)"; \
			$(MAKE) --no-print-directory tools-build; \
			touch $(TOOLS_ENSURE_STAMP); }

$(TOOLS_ENSURE_STAMP): $(TOOLS_ENSURE_DEPS)
	@printf 'Tools image inputs changed — rebuilding %s...\n' "$(DEV_IMAGE)"
	@$(MAKE) --no-print-directory tools-build
	@mkdir -p $(dir $@)
	@touch $@

##@ ── Database ────────────────────────────────────────────────────────────────

.PHONY: db-create
db-create: up-ensure ## Create the database if it does not exist. Override env: make db-create php_env=test
	@$(call log, dev-tools/bin/db-create --allow-no-creation $(php_env))
	@dev-tools/bin/db-create --allow-no-creation $(php_env)

.PHONY: db-roles-setup
db-roles-setup: up-ensure ## Bootstrap PostgreSQL roles and schema in the database. Override env: make db-roles-setup php_env=test
	@$(call log, dev-tools/bin/db-roles-setup $(php_env))
	@dev-tools/bin/db-roles-setup $(php_env)

.PHONY: db-migrate
db-migrate: up-ensure vendor/autoload.php ## Run Doctrine migrations (idempotent). Override env with: make db-migrate php_env=test
	@$(call log_c, $(COMPOSE_EXEC) -e APP_ENV=$(php_env) -e XDEBUG_MODE=off -e DATABASE_URL="$(ADMIN_DATABASE_URL)" app,bin/console doctrine:migrations:migrate --no-interaction --allow-no-migration)
	@$(COMPOSE_EXEC) \
		-e APP_ENV=$(php_env) \
		-e XDEBUG_MODE=off \
		-e DATABASE_URL=$(ADMIN_DATABASE_URL) \
		app bin/console doctrine:migrations:migrate --no-interaction --allow-no-migration

.PHONY: db-fixtures
db-fixtures: up-ensure vendor/autoload.php ## Purge and reload development fixtures (deterministic — safe to re-run). Override env with: make db-fixtures php_env=test
	@$(call log_c, $(COMPOSE_EXEC) -e APP_ENV=$(php_env) -e XDEBUG_MODE=off app,bin/console doctrine:fixtures:load --no-interaction)
	@$(COMPOSE_EXEC) \
		-e APP_ENV=$(php_env) \
		-e XDEBUG_MODE=off \
		-e DATABASE_URL=$(ADMIN_DATABASE_URL) \
		app bin/console doctrine:fixtures:load --no-interaction

.PHONY: db-setup
db-setup: db-create db-roles-setup db-migrate db-fixtures ## Full database setup (create, roles, migrate, fixtures). Override env: make db-setup php_env=test

.PHONY: db-migrations-validate
db-migrations-validate: ## Validate migration reversibility against GIT_TARGET_BRANCH
	@$(call log, dev-tools/bin/db-migrations-validate)
	@dev-tools/bin/db-migrations-validate

.PHONY: sql
sql: up-ensure ## SQL prompt for app_role. Override env with: make sql php_env=test
	@$(call log_c, $(COMPOSE_EXEC) -e PGPASSWORD="$${DB_ROLE_APP_PASSWORD}" -e PGOPTIONS="--search_path=$${DB_SCHEMA}" db,psql -U "$${DB_ROLE_APP}" -d $(if $(filter test,$(php_env)),"$${DB_NAME}_test","$${DB_NAME}"))
	@$(COMPOSE_EXEC) -e PGPASSWORD="$${DB_ROLE_APP_PASSWORD}" \
                     -e PGOPTIONS="--search_path=$${DB_SCHEMA}" \
                     db psql -U "$${DB_ROLE_APP}" -d $(if $(filter test,$(php_env)),"$${DB_NAME}_test","$${DB_NAME}")

.PHONY: sql-admin
sql-admin: up-ensure ## SQL prompt for admin_role. Override env with: make sql-admin php_env=test
	@$(call log_c, $(COMPOSE_EXEC) -e PGPASSWORD="$${DB_ROLE_ADMIN_PASSWORD}" \
 								   -e PGOPTIONS="--search_path=$${DB_SCHEMA}" \
 								   db,psql -U "$${DB_ROLE_ADMIN}" \
 								   		   -d $(if $(filter test,$(php_env)),"$${DB_NAME}_test","$${DB_NAME}"))
	@$(COMPOSE_EXEC) -e PGPASSWORD="$${DB_ROLE_ADMIN_PASSWORD}" \
					 -e PGOPTIONS="--search_path=$${DB_SCHEMA}" \
					 db \
					 psql -U "$${DB_ROLE_ADMIN}" \
					 	  -d $(if $(filter test,$(php_env)),"$${DB_NAME}_test","$${DB_NAME}")

##@ ── Quality gates ───────────────────────────────────────────────────────────

.PHONY: check
check: lint coverage test-php-integration test-php-functional db-migrations-validate infection ## Run every quality check: lints, coverage, integration/functional tests, migration validation, and mutation tests

.PHONY: lint
lint: lint-php lint-prettier lint-openapi deptrac phpstan lint-shell lint-github-workflows ## Run all linters

.PHONY: fix
fix: fix-php fix-prettier fix-github-workflows ## Run all auto-fixers

.PHONY: test
test: test-php test-python test-shell ## Run the full test suite

.PHONY: test-php
test-php: test-php-unit test-php-integration test-php-functional ## Run the full PHP test suite

.PHONY: coverage
coverage: coverage-php coverage-python coverage-shell ## Run the full coverage suite

##@ ── Linters & analysis ──────────────────────────────────────────────────────

# Not .PHONY — Make uses this file's timestamp to skip cache:clear when already fresh
var/cache/test/App_KernelTestDebugContainer.xml:
	@$(call log_c, $(COMPOSE_RUN_APP),bin/console cache:clear -e test)
	@$(COMPOSE_RUN_APP) bin/console cache:clear -e test

.PHONY: lint-php
lint-php: vendor/autoload.php var/cache/test/App_KernelTestDebugContainer.xml ## Check code style with PHP-CS-Fixer (dry-run, no changes written)
	@$(call log_c, $(COMPOSE_RUN_APP),composer lint-php)
	@$(COMPOSE_RUN_APP) composer lint-php

.PHONY: fix-php
fix-php: vendor/autoload.php ## Fix code style with PHP-CS-Fixer (writes changes in place)
	@$(call log_c, $(COMPOSE_RUN_APP),composer fix-php)
	@$(COMPOSE_RUN_APP) composer fix-php

.PHONY: phpstan
phpstan: vendor/autoload.php var/cache/test/App_KernelTestDebugContainer.xml ## Static analysis with PHPStan at max level
	@$(call log_c, $(COMPOSE_RUN_APP),composer phpstan -- analyze)
	@$(COMPOSE_RUN_APP) composer phpstan -- analyse

.PHONY: deptrac
deptrac: vendor/autoload.php ## Enforce hexagonal layer boundaries with Deptrac
	@$(call log_c, $(COMPOSE_RUN_APP),composer deptrac -- analyse --no-progress --report-uncovered)
	@$(COMPOSE_RUN_APP) composer deptrac -- analyse --no-progress --report-uncovered

.PHONY: infection
infection: vendor/autoload.php ## Run mutation tests with Infection (unit suite only; NOT included in lint)
	@$(call log_c, $(COMPOSE_RUN) -e APP_ENV=test -e XDEBUG_MODE=off app,composer infection)
	@$(COMPOSE_RUN) -e APP_ENV=test -e XDEBUG_MODE=off app composer infection

.PHONY: lint-prettier
lint-prettier: tools-ensure ## Check formatting with Prettier (JSON, YAML, Markdown, JS)
	@$(call log_c,$(_DOCKER_DEV_TOOLS_RUN),prettier \
		--config dev-tools/prettier.config.cjs \
		--ignore-path dev-tools/.prettierignore \
		--cache --cache-strategy metadata --cache-location=var/cache/.prettier-cache \
		--check "**/*.{json$(comma)json5$(comma)yaml$(comma)yml$(comma)md$(comma)js$(comma)cjs}")
	@$(_DOCKER_DEV_TOOLS_RUN) prettier \
		--config dev-tools/prettier.config.cjs \
		--ignore-path dev-tools/.prettierignore \
		--cache --cache-strategy metadata --cache-location=var/cache/.prettier-cache \
		--check "**/*.{json,json5,yaml,yml,md,js,cjs}"

.PHONY: fix-prettier
fix-prettier: tools-ensure ## Format files in place with Prettier (JSON, YAML, Markdown, JS)
	@$(call log_c,$(_DOCKER_DEV_TOOLS_RUN),prettier \
		--config dev-tools/prettier.config.cjs \
		--ignore-path dev-tools/.prettierignore \
		--cache --cache-strategy metadata --cache-location=var/cache/.prettier-cache \
		--write "**/*.{json$(comma)json5$(comma)yaml$(comma)yml$(comma)md$(comma)js$(comma)cjs}")
	@$(_DOCKER_DEV_TOOLS_RUN) prettier \
		--config dev-tools/prettier.config.cjs \
		--ignore-path dev-tools/.prettierignore \
		--cache --cache-strategy metadata --cache-location=var/cache/.prettier-cache \
		--write "**/*.{json,json5,yaml,yml,md,js,cjs}" | grep -v '(unchanged)' || true

.PHONY: lint-openapi
lint-openapi: tools-ensure openapi ## Lint OpenAPI spec with Spectral (generates spec first; requires: make up)
	@$(call log_c, $(_DOCKER_DEV_TOOLS_RUN),spectral lint var/openapi.json --ruleset dev-tools/spectral.yaml)
	@$(_DOCKER_DEV_TOOLS_RUN) spectral lint var/openapi.json --ruleset dev-tools/spectral.yaml

.PHONY: lint-shell
lint-shell: tools-ensure ## Lint shell scripts with shellcheck
	@SHELL_SCRIPTS="$(shell git ls-files -z --cached --others --exclude-standard \
                           | xargs -0 -I{} sh -c '[ -f "$$1" ] && printf "%s\0" "$$1"' _ {} \
                           | xargs -0 awk 'FNR==1 && /^#!.*sh/ { print FILENAME }')"; \
	[ -n "$$SHELL_SCRIPTS" ] || { printf 'No shell scripts to lint.\n'; exit 0; }; \
	$(call log_c,$(_DOCKER_DEV_TOOLS_RUN),shellcheck --rcfile=dev-tools/.shellcheckrc -a $$SHELL_SCRIPTS); \
	$(_DOCKER_DEV_TOOLS_RUN) shellcheck --rcfile=dev-tools/.shellcheckrc -a $$SHELL_SCRIPTS

.PHONY: lint-github-workflows
lint-github-workflows: tools-ensure ## Scan GitHub workflow files for issues
	@$(call log_c, $(_DOCKER_DEV_TOOLS_RUN),python3 dev-tools/bin/github_workflow_scan.py)
	$(_DOCKER_DEV_TOOLS_RUN) python3 dev-tools/bin/github_workflow_scan.py

.PHONY: fix-github-workflows
fix-github-workflows: tools-ensure ## Format GitHub workflow files in place
	@$(call log_c, $(_DOCKER_DEV_TOOLS_RUN),python3 dev-tools/bin/github_workflow_scan.py --fix-format)
	@$(_DOCKER_DEV_TOOLS_RUN) python3 dev-tools/bin/github_workflow_scan.py --fix-format

.PHONY: github-actions-outdated
github-actions-outdated: tools-ensure ## Reports outdated github actions
	@$(call log_c, $(_DOCKER_DEV_TOOLS_RUN),python3 dev-tools/bin/github_workflow_scan.py --report-outdated)
	@$(_DOCKER_DEV_TOOLS_RUN) python3 dev-tools/bin/github_workflow_scan.py --report-outdated

.PHONY: github-actions-update
github-actions-update: tools-ensure ## Update GitHub actions version in GitHub workflow files
	@$(call log_c, $(_DOCKER_DEV_TOOLS_RUN),python3 dev-tools/bin/github_workflow_scan.py --update)
	@$(_DOCKER_DEV_TOOLS_RUN) python3 dev-tools/bin/github_workflow_scan.py --update

##@ ── Tests ───────────────────────────────────────────────────────────────────

.PHONY: test-php-unit
test-php-unit: vendor/autoload.php ## Run unit tests only
	@$(call log_c, $(COMPOSE_RUN) -e APP_ENV=test -e XDEBUG_MODE=off app,composer test-unit)
	@$(COMPOSE_RUN) -e APP_ENV=test -e XDEBUG_MODE=off app composer test-unit

.PHONY: test-php-integration
test-php-integration: up-ensure vendor/autoload.php ## Run integration tests only (real DB)
	@$(MAKE) --no-print-directory db-migrate php_env=test
	@$(call log_c, $(COMPOSE_EXEC) -e APP_ENV=test -e XDEBUG_MODE=off app,composer test-integration)
	@$(COMPOSE_EXEC) -e APP_ENV=test -e XDEBUG_MODE=off app composer test-integration

.PHONY: test-php-functional
test-php-functional: up-ensure vendor/autoload.php ## Run functional tests only
	@$(MAKE) --no-print-directory db-migrate php_env=test
	@$(call log_c, $(COMPOSE_EXEC) -e APP_ENV=test -e XDEBUG_MODE=off app,composer test-functional)
	@$(COMPOSE_EXEC) -e APP_ENV=test -e XDEBUG_MODE=off app composer test-functional

.PHONY: test-python
test-python: tools-ensure ## Run the Python test suite
	@$(call log_c, $(_DOCKER_DEV_TOOLS_RUN),cd dev-tools && pytest -c pyproject.toml tests/python)
	@$(_DOCKER_DEV_TOOLS_RUN) bash -c 'cd dev-tools && pytest -c pyproject.toml tests/python'

# Useful options:
# -p to show the 10 slowest (or --profile-limit N for N slowest)
# -j N parallel executions (but depends on machine)
.PHONY: test-shell
test-shell: tools-ensure ## Run the shellspec unit test suite for dev-tools/bin/, dev-tools/lib/, and dev-tools/.githooks/
	@$(call log_c, $(_DOCKER_DEV_TOOLS_RUN),bash -c 'cd dev-tools && shellspec tests/shell')
	@$(_DOCKER_DEV_TOOLS_RUN) bash -c 'cd dev-tools && shellspec tests/shell'

.PHONY: test-shell-focus
test-shell-focus: tools-ensure ## Run the shellspec unit test suite for Describe/Examples preceding with an f
	@$(call log_c, $(_DOCKER_DEV_TOOLS_RUN),cd dev-tools && shellspec --focus tests/shell)
	@$(_DOCKER_DEV_TOOLS_RUN) bash -c 'cd dev-tools && shellspec --focus tests/shell'

##@ ── Coverage ────────────────────────────────────────────────────────────────

.PHONY: coverage-php
coverage-php: up-ensure vendor/autoload.php ## Run unit tests with coverage enforcement (exits non-zero if below threshold)
	@$(call log_c, $(COMPOSE_RUN) -e APP_ENV=test -e XDEBUG_MODE=off app,composer coverage)
	@$(COMPOSE_RUN) -e APP_ENV=test -e XDEBUG_MODE=off app composer coverage
	@$(call log_c, $(_DOCKER_DEV_TOOLS_RUN),dev-tools/bin/coverage-diff)
	@$(_DOCKER_DEV_TOOLS_RUN) dev-tools/bin/coverage-diff

.PHONY: coverage-python
coverage-python: tools-ensure ## Run Python tests with HTML coverage report in coverage/python/
	@rm -rf var/coverage/python
	@$(call log_c, $(_DOCKER_DEV_TOOLS_RUN),cd dev-tools && pytest -c pyproject.toml --cov --cov-report=html tests/python)
	@$(_DOCKER_DEV_TOOLS_RUN) bash -c 'cd dev-tools && pytest -c pyproject.toml --cov --cov-report=html tests/python'

.PHONY: coverage-shell
coverage-shell: tools-ensure ## Run shellspec with kcov coverage for dev-tools/bin/, dev-tools/lib/, and dev-tools/.githooks/
	@rm -rf var/coverage/shell && mkdir -p var/coverage/shell
	@$(call log_c, $(_DOCKER_DEV_TOOLS_RUN),cd dev-tools && shellspec --kcov tests/shell)
	@$(_DOCKER_DEV_TOOLS_RUN) bash -c 'cd dev-tools && shellspec --kcov tests/shell'

##@ ── App commands ────────────────────────────────────────────────────────────

.PHONY: bash
bash: up-ensure ## Runs bash in app container
	@$(call log_c, $(COMPOSE_EXEC_APP),bash)
	@$(COMPOSE_EXEC_APP) bash

.PHONY: composer-install
composer-install: ## Install PHP dependencies inside the app container
	@$(call log_c, $(COMPOSE_RUN_APP),composer install)
	@$(COMPOSE_RUN_APP) composer install

.PHONY: composer-update
composer-update: ## Update PHP dependencies inside the app container
	@$(call log_c, $(COMPOSE_RUN_APP),composer update)
	@$(COMPOSE_RUN_APP) composer update

# Not .PHONY — Make uses these files' timestamps to skip composer install when up to date
composer.lock: composer.json
	@$(MAKE) --no-print-directory composer-update
	@# ensure the file is newer than composer.json even if the file hasn't changed.
	@# Note: even if composer says it write the file, the filesystem might see no
	@# changes and decides to not change the modify time of the file
	@touch composer.lock

vendor/autoload.php: composer.lock
	@$(MAKE) --no-print-directory composer-install
	@# ensure the file is newer than composer.lock even if the file hasn't changed.
	@# Note: even if composer says it write the file, the filesystem might see no
	@# changes and decides to not change the modify time of the file
	@touch vendor/autoload.php

.PHONY: jwt-keys
jwt-keys: ## Generate JWT RSA key pair in config/jwt/ (skips if already present)
	@$(call log_c, $(COMPOSE_RUN_APP),bin/console lexik:jwt:generate-keypair --skip-if-exists)
	@$(COMPOSE_RUN_APP) bin/console lexik:jwt:generate-keypair --skip-if-exists

# Not .PHONY — Make uses these files' timestamps to skip keypair generation when already present
config/jwt/private.pem config/jwt/public.pem &:
	@$(call log_c, $(COMPOSE_RUN_APP),bin/console lexik:jwt:generate-keypair)
	@$(COMPOSE_RUN_APP) bin/console lexik:jwt:generate-keypair

.PHONY: openapi
openapi: vendor/autoload.php ## Export OpenAPI spec to var/openapi.json (run: make start first)
	@$(call log_c, $(COMPOSE_RUN_APP),bin/console nelmio:apidoc:dump --format=json)
	@mkdir -p var && $(COMPOSE_RUN_APP) php bin/console nelmio:apidoc:dump --format=json > var/openapi.json

##@ ── Help ────────────────────────────────────────────────────────────────────

.PHONY: help
help: ## Show available make targets
	@awk 'BEGIN {FS = ":.*?## "}; \
		/^##@ / { s = substr($$0, 5); gsub(/─/, "", s); gsub(/^[[:space:]]+|[[:space:]]+$$/, "", s); printf "\n\033[1;33m%s\033[0m\n", s }; \
		/^[a-zA-Z_-]+:.*?## / { printf "  \033[36m%-25s\033[0m %s\n", $$1, $$2 }' \
		$(MAKEFILE_LIST)
