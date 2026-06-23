# 401 — Definition of Done

A PR is not ready to merge unless every item below passes — no exceptions
without a documented, labelled bypass (see [Bypasses](#bypasses) below).

---

## Automated Quality Gate (CI Must Be Green)

Every check in this section runs automatically in the `CI` workflow on every PR.
A red CI status blocks merge.

### Prettier clean

- [ ] All `*.md`, `*.yaml`, `*.yml`, and `*.json` files pass `prettier --check`.
- Fix locally: `make fix-prettier`
- **Hotfix bypass:** No — always enforced.

### shellcheck clean

- [ ] All files under `dev-tools/bin/` and `.githooks/` pass shellcheck (runs on every
      PR regardless of which files were changed).
- Run locally: `make lint-shell`
- **Hotfix bypass:** No — always enforced.

### PHP-CS-Fixer clean

- [ ] `make lint-php` exits 0 with no formatting violations.
- Fix locally: `make fix-php`
- **Hotfix bypass:** No — always enforced.

### PHPStan clean (max level)

- [ ] `make phpstan` exits 0 with no errors.
- **Hotfix bypass:** Yes — PHPStan is skipped when the `hotfix` label is
  applied. The skip is logged in the workflow summary. The violation must be
  resolved before the next non-hotfix merge.

### Unit tests pass with 100 % coverage

- [ ] `make test-php-unit` exits 0.
- [ ] Coverage gate `--min-coverage=100` on the `Unit` testsuite passes (PCOV
      driver).
- **Hotfix bypass:** Yes — coverage gate is skipped when the `hotfix` label is
  applied; unit tests still run without the coverage threshold. The gap must
  reach 100 % before the next non-hotfix merge.

### Functional tests pass

- [ ] `make test-php-functional` exits 0.
- **Hotfix bypass:** No — always enforced, including on `hotfix`-labelled PRs.

---

## Code Review Checklist (Human Gate)

A reviewer must confirm every item below before approving.

### PR description complete

- [ ] The PR title follows Conventional Commits format (e.g.
      `feat: add user login`, `fix: resolve null pointer in auth`).
- [ ] The PR body explains **why** the change is made, not just what files were
      changed. A description that only restates the diff is incomplete.

### Documentation updated if behaviour changed

- [ ] Any change that alters a user-visible command, workflow, or API contract
      has a corresponding update in the relevant file under `docs/`. A behaviour
      change without a doc update is a PR defect, not a documentation gap.

### No "ask me" placeholders

- [ ] All code, configuration, and documentation is self-contained. A reviewer
      should be able to understand the change without asking the author for
      clarification. If context is needed, it belongs in the PR description or a
      code comment.

### No debug or dead code

- [ ] None of the following appear in the diff: `dd()`, `var_dump()`, `dump()`,
      commented-out code blocks, or `TODO` comments without a linked issue
      number. Any of these is grounds for rejection.

---

## Bypasses

Bypasses require explicit labelling and carry a mandatory cleanup obligation.
They are not discretionary shortcuts.

### `hotfix` label

**What it relaxes:** PHPStan analysis and the unit test coverage gate
(`--min-coverage=100`). Unit tests still run; they just run without the coverage
threshold.

**What remains enforced:** Prettier, shellcheck, PHP-CS-Fixer, functional tests,
and all human review checklist items.

**Cleanup obligation:** PHPStan must pass at max level and unit test coverage
must return to 100 % before the next non-hotfix PR is merged. Open a follow-up
issue at the time the hotfix lands; do not let the gap carry across more than
one release cycle.

### `no-ci` label

**What it relaxes:** All automated CI checks — Docker image build, Prettier,
shellcheck, PHP-CS-Fixer, PHPStan, unit tests, and functional tests.

**Audit trail:** When `no-ci` is applied, the CI workflow runs a dedicated audit
step that logs the bypassing actor, the PR URL, and the list of all skipped
checks to the job log as a warning annotation (`::warning`). This record is
visible in the GitHub Actions run log and in the PR checks interface.

**Cleanup obligation:** All bypassed checks must pass in a follow-up PR before
any subsequent merge. The `no-ci` label is reserved for extreme emergencies
(e.g., production is down and the fix cannot wait for CI). Its use without a
documented incident justification is a process violation.
