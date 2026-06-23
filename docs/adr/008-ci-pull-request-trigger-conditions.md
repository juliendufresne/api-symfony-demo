# ADR-008: CI Pull-Request Trigger Conditions

## Status

Accepted

## Context

The CI workflow (`.github/workflows/ci.yml`) must decide which pull-request
activity types trigger the quality pipeline. GitHub exposes a broad set of
`pull_request` event types; picking the wrong set either misses runs that matter
or fires the 10-minute pipeline for events that cannot change the outcome.

Three labels influence CI behaviour: `no-ci` (skip quality checks entirely),
`hotfix` (skip PHPStan), and `preview` (build and push a production image).
This makes label changes a candidate trigger worth evaluating.

## Options Considered

### Option 1 — Trigger on `labeled` and `unlabeled` in addition to code-change events

Subscribe to `opened`, `synchronize`, `reopened`, `labeled`, and `unlabeled`.

**Pros:**

- Adding `no-ci`, `hotfix`, or `preview` automatically kicks off a new run with
  the updated label set visible to job conditions.

**Cons:**

- Every label change fires the trigger — including unrelated ones such as
  `documentation` or `needs-review`. The pipeline reruns for no actionable
  reason, burning CI minutes.
- Filtering by label name at the job level (`if: github.event.label.name == 'hotfix'`)
  does not help: skipped jobs still emit `skipped` check runs, which overwrite a
  previous `success` on the same commit SHA and break required-status-checks.
- Caching on a label-combination key still spins up a runner on every label
  event to evaluate the key.

### Option 2 — Separate workflow triggered only on specific labels

Use a dedicated workflow with `types: [labeled]` and gate on
`github.event.label.name`.

**Pros:**

- The main quality workflow is not affected by label events.

**Cons:**

- GitHub's `on: pull_request` trigger cannot filter by a specific label name;
  job-level `if` conditions are still required, reintroducing the `skipped`
  check-run problem from Option 1.
- Re-triggering via the GitHub API (`gh api /actions/runs/{id}/rerun`) replays
  the original event payload: `github.event.pull_request.labels.*.name` reflects
  the labels at the time of the _original_ trigger, so a newly added label
  remains invisible to job conditions.

### Option 3 — Trigger only on code-change events (chosen)

Subscribe to `opened`, `synchronize`, and `reopened` only.

**Pros:**

- The pipeline runs exactly when the code under review changes — no spurious
  reruns from label activity.
- Required-status-check integrity is preserved: no `skipped` check runs overwrite
  earlier `success` results.
- Job conditions that read `github.event.pull_request.labels.*.name` work
  correctly because they evaluate the label set at the moment the workflow is
  triggered, not at the moment a label was applied.

**Cons:**

- Adding `no-ci`, `hotfix`, or `preview` does not automatically trigger a new
  run. The author must click **Re-run all jobs** in the GitHub UI. Acceptable
  because these labels are applied infrequently and intentionally.

## Decision

Trigger the CI workflow on `opened`, `synchronize`, and `reopened` only. Add a
`concurrency` group to cancel in-progress runs for the same PR when a new event
arrives, keyed on `<workflow>-<PR number>` for pull-request events and
`<workflow>-<ref>` for push/dispatch events. `cancel-in-progress` is `true` only
for pull-request events so that staging deploy triggers on `main` are never
dropped.

## Consequences

- No CI run is created when any label is added or removed.
- Rapid consecutive pushes to the same PR cancel the earlier in-progress run,
  reducing queue time and cost.
- After applying `no-ci`, `hotfix`, or `preview`, the author must manually
  trigger a re-run via the GitHub UI for the label to take effect.
