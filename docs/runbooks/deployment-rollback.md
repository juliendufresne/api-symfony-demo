# Failed ECS Deployment Rollback

## Symptom

`deploy-production.yml` or `deploy-staging.yml` completes without error, but one
or more of the following is true:

- The `/health` endpoint returns a non-2xx response after deployment
- ECS tasks enter a crash loop (task count oscillates; old tasks keep stopping
  and new ones never reach RUNNING)
- CloudWatch logs show application startup errors immediately after task launch

## Cause

A faulty image was pushed to ECR and the ECS task definition was updated to use
it. The previous version is still in ECR — the image for every commit that
passed CI is retained there indefinitely.

## Resolution

**Production** — re-deploy the last-known-good commit by pushing a new semver
tag that points to its SHA. `deploy-production.yml` is triggered by tag pushes
and uses the commit SHA to locate the correct image in ECR.

**1. Identify the last-known-good commit SHA.**

```bash
git log --oneline
```

Pick the SHA of the commit you want to roll back to (the last deploy that was
healthy).

**2. Confirm that image exists in ECR.**

```bash
aws ecr describe-images \
  --repository-name "$ECR_REPOSITORY" \
  --query 'sort_by(imageDetails, &imagePushedAt)[*].imageTags' \
  --output table
```

Replace `$ECR_REPOSITORY` with the ECR repository name (the `ECR_REPOSITORY`
GitHub repository variable, e.g. `my-project`). The target SHA must appear in
the list.

**3. Push a new semver tag pointing to that SHA.**

```bash
git tag v<next-patch> <previous-sha>
git push origin v<next-patch>
```

Example: if the last good release was `v1.4.2` and the bad one was `v1.4.3`, tag
the good commit as `v1.4.4`:

```bash
git tag v1.4.4 <previous-sha>
git push origin v1.4.4
```

This triggers `deploy-production.yml`, which re-tags the SHA image with the new
semver tag and runs `terraform apply` for production. The faulty `v1.4.3` image
remains in ECR but is no longer deployed.

**4. Confirm the rollback deployed successfully.**

Watch the workflow run:

```bash
gh run watch
```

Once the run shows `✓ completed`, verify the health endpoint returns HTTP 200:

```bash
curl -sf https://api.<your-domain>/health && echo "OK"
```

If ECS tasks are still cycling, check CloudWatch Logs for the service — the new
tasks should reach `RUNNING` and stop restarting within a few minutes of the
workflow completing.

**Staging** — staging deploys on every merge to `main` via `deploy-staging.yml`.
Roll back staging by reverting the bad commit via a PR to `main`:

```bash
git revert <bad-sha>
git push origin HEAD:revert/<bad-sha>
```

Open a PR from `revert/<bad-sha>` -> `main`. Once merged, `deploy-staging.yml`
re-deploys with the reverted image automatically.
