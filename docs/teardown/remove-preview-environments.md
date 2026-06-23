# Removing Preview Environments

Removes per-PR preview deployments while leaving staging and production intact.

## What this removes

- `ops/infra/environments/preview/` — per-PR ECS task, ALB host-based routing rule, DNS
  record; one Terraform workspace per open PR
- `ops/infra/environments/preview-shared/` — shared RDS instance for preview schemas
  (`preview_N`), shared ECS cluster used by all preview PRs
- `.github/workflows/deploy-preview.yml` — creates or updates a preview environment on PR
  push
- `.github/workflows/destroy-preview.yml` — tears down the environment when a PR is closed

## What this does NOT remove

- `ops/infra/environments/staging/` — untouched
- `ops/infra/environments/production/` — untouched
- `ops/infra/main/` — shared VPC, ALB, ECR, security groups — untouched
- `ops/infra/bootstrap/` — S3 state bucket, DynamoDB lock table — untouched

---

## Warning

`preview-shared` contains a shared RDS instance with per-PR schemas. Destroying it drops all
`preview_N` schemas. Close all open PRs that have active preview environments and wait for
the `destroy-preview` workflow to run automatically, or manually destroy each PR workspace
first. Proceeding while PR schemas are live will cause data loss.

---

## Step 1 — Destroy preview-shared infrastructure

```bash
cd ops/infra/environments/preview-shared
terraform init -backend-config=backend.tfvars
terraform destroy -var-file=preview-shared.tfvars
```

> `skip_final_snapshot = true` is set in the preview-shared RDS module — no RDS snapshot
> is taken when the instance is destroyed.

---

## Step 2 — Delete preview Terraform directories

```bash
rm -rf ops/infra/environments/preview/
rm -rf ops/infra/environments/preview-shared/
```

---

## Step 3 — Delete preview GitHub Actions workflows

```bash
rm .github/workflows/deploy-preview.yml
rm .github/workflows/destroy-preview.yml
```

---

## Step 4 — GitHub repository cleanup

Delete the `preview` GitHub environment (Settings → Environments). This also removes any
secrets scoped to that environment.

Review the following repository-level variables before deleting — staging may also use them:

- `DEV_DOMAIN` — used to construct preview URLs (`pr-N.{DEV_DOMAIN}`); check if
  `deploy-staging.yml` also references it before removing
- `CLOUDFLARE_ZONE_ID` — used to create DNS records for preview URLs; check if staging
  uses it

If only preview used these variables, delete them from Settings → Secrets and variables →
Actions.

---

## Verification

After completing the steps above, confirm the Terraform state bucket no longer contains
preview state:

```bash
aws s3 ls s3://<TF_STATE_BUCKET>/preview/
```

The command should return no output (empty or no such prefix).
