# Contributing

Thank you for contributing! This guide covers everything you need to get your
changes reviewed and merged without maintainer feedback on avoidable style or
tooling issues.

## Prerequisites

| Tool   | Purpose                                        |
| ------ | ---------------------------------------------- |
| Docker | Runs the dev-tools image and the app container |
| Git    | Version control                                |
| Make   | Task runner — entry point for all dev commands |

## Development environment

First-time setup (run once after cloning):

```bash
make install
```

Start the development server:

```bash
make up
```

All linting, testing, and formatting runs inside the **dev-tools Docker image**
(tagged `dev-tools`). The image is built automatically the first time you run
any `make lint-*`, `make test-*`, or `make coverage-*` target. To rebuild it
manually after `docker/Dockerfile.dev-tools` changes:

```bash
make tools-build
```

## Branching strategy

`main` is the protected default branch. Open a feature branch before making any
changes:

| Branch pattern  | Use case                               |
| --------------- | -------------------------------------- |
| `feat/<slug>`   | New features                           |
| `fix/<slug>`    | Bug fixes                              |
| `hotfix/<slug>` | Critical production fixes              |
| `chore/<slug>`  | Maintenance tasks (no production code) |
| `docs/<slug>`   | Documentation-only changes             |

## Commit messages

Conventional commits are **required** and enforced by commitlint in CI.

**Format:** `<type>(<scope>): <subject>`

| Part        | Rules                                           |
| ----------- | ----------------------------------------------- |
| `<type>`    | One of the allowed types (see below)            |
| `<scope>`   | Optional, free-form (e.g. `auth`, `health`)     |
| `<subject>` | Imperative mood, no trailing period, ≤ 72 chars |

**Allowed types:** `build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`,
`refactor`, `revert`, `style`, `test`

**Breaking changes:** append `!` after the type, e.g.
`feat!: remove legacy endpoint`.

See `commitlint.config.cjs` for the full ruleset.

## PR process

1. Push your branch and open a PR against `main`.
2. Fill in the PR template (`.github/PULL_REQUEST_TEMPLATE.md`).
3. The CI quality gate runs automatically: shellcheck, PHP linting, PHPStan,
   Prettier check, shellspec tests.
4. A reviewer from `CODEOWNERS` will be assigned automatically.
5. Address any reviewer comments; CI must be green before merge.

## Linting & testing commands

Run these locally before pushing to catch issues early.

### Shell linting

```bash
# Run shellcheck on all schell scripts
make lint-shell
```

### PHP linting

```bash
# Check code style with PHP-CS-Fixer (dry-run, no changes written)
make lint-php

# Auto-fix PHP code style
make fix-php
```

### Static analysis

```bash
# PHPStan at max level
make phpstan
```

### Formatting

```bash
# Check formatting — Prettier on *.{json,yaml,yml,md,js,cjs}
make lint-prettier

# Auto-fix formatting in place
make fix-prettier
```

### PHP tests

```bash
# Run the full PHP test suite (unit + functional)
make test-php

# Unit tests only
make test-php-unit

# Functional tests only
make test-php-functional
```

### Shell tests

```bash
# Run the shellspec test suite (tests/shell/)
make test-shell
```

### Coverage

```bash
# PHP coverage (PCOV) with threshold enforcement
make coverage-php

# Shell coverage with kcov
make coverage-shell
```

## Running all checks at once

```bash
make lint && make test
```

This runs all linters (shellcheck, PHP-CS-Fixer, PHPStan, Prettier, GitHub
workflow scan) followed by the full test suite (PHP unit + functional,
shellspec, Python). All targets must pass before opening a PR.
