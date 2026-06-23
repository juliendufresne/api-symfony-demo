# Commands reference

Quick-reference for all `make` targets. Scan the section header for the command
you need.

## Project setup

| Command                               | Description                                                                              | When to use                                                                                                            |
| ------------------------------------- | ---------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| `make install`                        | First-time project setup: creates `.env.local`, generates HTTPS cert, installs Git hooks | Once, immediately after cloning                                                                                        |
| `make install domain=myapp.localhost` | Same as above with a custom domain                                                       | When running alongside another instance of this project (see [103-multiple-instances.md](./103-multiple-instances.md)) |

## Container lifecycle

| Command        | Description                                                                | When to use                                                                                                                |
| -------------- | -------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| `make cert`    | Generate a browser-trusted HTTPS certificate for the configured `DOMAIN`   | After `make install`; re-run if the certificate is missing or expired                                                      |
| `make build`   | Build the Docker image                                                     | Rarely — `make up` builds automatically when needed                                                                        |
| `make up`      | Start Traefik (if stopped) and the app container; rebuilds image if needed | Start of every dev session                                                                                                 |
| `make restart` | Rebuild image, reinstall packages, and recreate containers                 | After changes to `Dockerfile`, `composer.json`, or `composer.lock`; use instead of `make up` when the image itself changed |
| `make down`    | Stop and remove app containers (Traefik stays running)                     | When freeing resources; safe to run at any time                                                                            |
| `make logs`    | Stream app container logs                                                  | Debugging runtime errors                                                                                                   |

> `up-ensure` is an internal target called automatically by other targets. It
> starts the app containers when stopped and rebuilds + recreates them when
> `ops/docker/compose.yaml`, the app `Dockerfile`, its dev config inputs, or the
> `.env` files change. It is not intended for direct use — run `make build`
> then `make up` (or `make restart`) directly to force a recreate.

## Dev-tools

The dev toolbox image (`dev-tools`) bundles tools that run outside the app
container: shellcheck, Prettier, the GitHub workflow scanner, and shellspec.
Lint and test targets build it automatically when needed.

| Command            | Description                                                        | When to use                                       |
| ------------------ | ------------------------------------------------------------------ | ------------------------------------------------- |
| `make tools-build` | Build the dev toolbox image from `ops/docker/dev-tools/Dockerfile` | After modifying `ops/docker/dev-tools/Dockerfile` |

> `tools-ensure` is an internal target called automatically by lint and test
> targets. It builds the dev toolbox image when it is missing and rebuilds it
> when `ops/docker/dev-tools/Dockerfile` or the `.env` files change. It is not
> intended for direct use — run `make tools-build` directly to force a rebuild.

## Quality / lint

| Command                      | Description                                                                                                | When to use                                                          |
| ---------------------------- | ---------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| `make lint`                  | Run all linters in sequence: `lint-shell`, `lint-github-workflows`, `lint-php`, `lint-prettier`, `phpstan` | Before committing; also run by the `pre-commit` hook on staged files |
| `make lint-php`              | Check PHP code style with PHP-CS-Fixer (dry-run — no changes written)                                      | Checking style without modifying files                               |
| `make lint-shell`            | Run `shellcheck` on all scripts in `dev-tools/bin/`                                                        | After editing any shell script                                       |
| `make lint-prettier`         | Check formatting of JSON, YAML, Markdown, and JS files with Prettier                                       | After editing any of those file types                                |
| `make lint-github-workflows` | Scan `.github/workflows/` files for issues                                                                 | After editing workflow YAML                                          |
| `make phpstan`               | Static analysis with PHPStan at maximum level                                                              | Before committing PHP changes                                        |

> `lint-staged` is a hook-driven target called by the `pre-commit` hook. It
> lints only staged files and is not intended for direct use.

## Auto-fix

| Command             | Description                                                      | When to use                                      |
| ------------------- | ---------------------------------------------------------------- | ------------------------------------------------ |
| `make fix`          | Run all auto-fixers in sequence: `fix-php`, `fix-prettier`       | Quick cleanup before committing                  |
| `make fix-php`      | Fix PHP code style in place with PHP-CS-Fixer                    | After writing new PHP code                       |
| `make fix-prettier` | Format JSON, YAML, Markdown, and JS files in place with Prettier | After writing or editing any of those file types |

> `fix-staged` is a hook-driven target called by the `pre-commit` hook. It
> auto-fixes only staged files and is not intended for direct use.

## Test

| Command                    | Description                                                  | When to use                                                   |
| -------------------------- | ------------------------------------------------------------ | ------------------------------------------------------------- |
| `make test`                | Run all test suites: `test-python`, `test-shell`, `test-php` | Full regression check; also run by the `pre-push` hook        |
| `make test-php`            | Run all PHP tests: unit + functional                         | After PHP changes                                             |
| `make test-php-unit`       | Run the PHPUnit Unit suite only                              | Fast feedback on business logic changes                       |
| `make test-php-functional` | Run the PHPUnit Functional suite only                        | Testing HTTP endpoints and integration points                 |
| `make test-shell`          | Run the shellspec suite for all scripts in `dev-tools/bin/`  | After editing shell scripts                                   |
| `make test-shell-focus`    | Run only shellspec examples prefixed with `f`                | Focused debugging of a specific shell test                    |
| `make test-python`         | _(not yet implemented — placeholder stub)_                   | Reserved for future Python tests; prints a notice and exits 0 |

> Tests always run with `XDEBUG_MODE=off` (enforced in the Makefile) regardless
> of `.env.local`, preventing performance regressions from Xdebug overhead.

## Coverage

| Command               | Description                                                                        | When to use                                 |
| --------------------- | ---------------------------------------------------------------------------------- | ------------------------------------------- |
| `make coverage`       | Run all coverage suites: `coverage-shell`, `coverage-php`                          | Before pushing to confirm the coverage gate |
| `make coverage-php`   | Run PHPUnit Unit suite with coverage; exits non-zero if below `COVERAGE_THRESHOLD` | Verifying PHP coverage before push          |
| `make coverage-shell` | Run shellspec with kcov coverage for scripts                                       | Checking shell test coverage                |

> `COVERAGE_THRESHOLD` is set in `.env` (default: `100`). The `pre-push` hook
> enforces this value — do not lower it in `.env.local`.

## Misc

| Command        | Description                                       | When to use                                                |
| -------------- | ------------------------------------------------- | ---------------------------------------------------------- |
| `make openapi` | Export OpenAPI spec to `var/openapi.json`         | After adding or changing API endpoints; requires `make up` |
| `make help`    | Show all available make targets with descriptions | Quick reminder of available commands                       |
