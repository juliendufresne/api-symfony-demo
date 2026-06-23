# Manual Pipeline Re-trigger

## Symptom

A CI workflow failed but the failure is not caused by application code — for
example:

- "Error communicating with the Docker daemon" (runner infrastructure issue)
- GitHub API rate-limit errors during dependency install
- Timeout on a network fetch that succeeds on retry
- Job cancelled due to GitHub Actions infrastructure outage

## Cause

GitHub Actions runner or infrastructure flakiness. The commit and code are
correct; the workflow simply needs to run again.

## Resolution

**Option A — Re-trigger via GitHub CLI.**

```bash
# Re-run CI on the main branch
gh workflow run ci.yml --ref main

# Re-run CI on a feature branch or PR branch
gh workflow run ci.yml --ref feature/my-branch
```

Confirm the run started:

```bash
gh run list --workflow=ci.yml --limit 5
```

**Option B — Re-trigger via the GitHub Actions UI.**

1. Navigate to the repository on GitHub.
2. Click **Actions** -> select the **CI** workflow.
3. Find the failed run and click **Re-run all jobs** (top-right of the run
   detail page).

**Option C — Push an empty commit to re-trigger push-based checks.**

```bash
git commit --allow-empty -m "chore: re-trigger CI"
git push
```

Use this only on branches where a new commit is acceptable. Do not push empty
commits to `main`.

**Confirming the re-run succeeds.**

```bash
gh run watch
```

This streams the live log of the most recent run. Exit with `Ctrl+C` once the
run completes.
