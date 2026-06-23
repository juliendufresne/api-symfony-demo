# Removing Terraform / AWS Infrastructure

Removes the entire AWS infrastructure managed by Terraform under `ops/infra/`, related
GitHub Actions deployment workflows, and associated GitHub repository settings.

## What this removes

**Terraform environments** (in destroy order):

- `ops/infra/environments/production/` — ECS service, RDS PostgreSQL,
  ALB listener rules, SSM parameters, CloudWatch log groups, ACM certificate reference
- `ops/infra/environments/staging/` — same stack as production, separate environment
- `ops/infra/environments/preview/` and `ops/infra/environments/preview-shared/` — see
  `remove-preview-environments.md`
- `ops/infra/main/` — VPC, subnets, ALB, ECR repository, security groups, IAM roles for ECS
- `ops/infra/bootstrap/` — S3 bucket for Terraform remote state, DynamoDB lock table, OIDC
  IAM role for GitHub Actions

**GitHub Actions workflows** (deleted):

| Workflow                | Removes                                        |
| ----------------------- | ---------------------------------------------- |
| `deploy-production.yml` | Production deploys on release                  |
| `deploy-staging.yml`    | Staging deploys on merge to main               |
| `deploy-preview.yml`    | Per-PR preview environments                    |
| `destroy-preview.yml`   | Preview teardown on PR close                   |
| `release.yml`           | Semver tags used for ECR image versioning      |
| `apply-settings.yml`    | Infrastructure drift detection / settings sync |

**Workflows to keep:**

| Workflow                     | Reason                                              |
| ---------------------------- | --------------------------------------------------- |
| `security.yml`               | GitHub security scanning — infra-independent        |
| `composer-version-check.yml` | PHP version compatibility check — infra-independent |
| `auto-label.yml`             | PR labeling — infra-independent                     |
| `ci.yml`                     | Tests and linting — infra-independent               |

---

## Warning

**This is irreversible.** Destroying production infrastructure drops live databases and
terminates running services. The staging and production RDS modules have
`skip_final_snapshot = false` — a final snapshot is taken before destroy, which is good, but
that snapshot incurs cost until you manually delete it from the AWS RDS console.

---

## Step 1 — Destroy environments in reverse dependency order

Destroy preview environments first if they have not already been removed (see
`remove-preview-environments.md`).

### Production

```bash
cd ops/infra/environments/production
terraform init -backend-config=backend.tfvars
terraform destroy -var-file=production.tfvars
```

### Staging

```bash
cd ops/infra/environments/staging
terraform init -backend-config=backend.tfvars
terraform destroy -var-file=staging.tfvars
```

### Main (shared networking and ECR)

Before destroying `main`, you must empty the ECR repository. Terraform will refuse to delete
a non-empty repository:

```bash
aws ecr batch-delete-image \
  --repository-name <your-ecr-repo-name> \
  --image-ids "$(aws ecr list-images \
    --repository-name <your-ecr-repo-name> \
    --query 'imageIds[*]' \
    --output json)"
```

Then destroy:

```bash
cd ops/infra/main
terraform init -backend-config=backend.tfvars
terraform destroy -var-file=main.tfvars
```

### Bootstrap (S3 state bucket and DynamoDB lock table)

The S3 bucket has a `prevent_destroy = true` lifecycle rule in
`ops/infra/bootstrap/main.tf`. You must remove that block before Terraform will allow
destruction:

```hcl
# In ops/infra/bootstrap/main.tf, DELETE the lifecycle block from aws_s3_bucket:
lifecycle {
  prevent_destroy = true
}
```

Then destroy:

```bash
cd ops/infra/bootstrap
terraform init
terraform destroy
```

> Alternatively, delete the S3 bucket and DynamoDB table via the AWS console without running
> `terraform destroy` — Terraform state is already gone once the prior environments are
> destroyed.

---

## Step 2 — Delete the infrastructure directory

```bash
rm -rf ops/infra/
```

---

## Step 3 — Delete deployment workflows

```bash
rm .github/workflows/deploy-production.yml
rm .github/workflows/deploy-staging.yml
rm .github/workflows/deploy-preview.yml
rm .github/workflows/destroy-preview.yml
rm .github/workflows/release.yml
rm .github/workflows/apply-settings.yml
```

---

## Step 4 — GitHub repository cleanup

**Delete environments** (Settings → Environments): `production`, `staging`, `preview`,
`repository-settings`, `infrastructure`.

**Delete secrets** (Settings → Secrets and variables → Actions):

- `AWS_ROLE_ARN` — OIDC role for GitHub Actions to assume
- `CLOUDFLARE_API_TOKEN` — used for DNS record management in preview environments

**Review and delete infrastructure-specific variables** — any variables prefixed with `AWS_`
or referencing your domain, ECR registry URI, or ECS cluster names.

---

## Step 5 — Optional documentation cleanup

These docs describe infrastructure that no longer exists:

```bash
rm docs/001-project-setup.md      # initial AWS setup guide
rm docs/301-infrastructure.md     # architecture overview
rm docs/302-github-settings.md    # GitHub environment and secret configuration
rm docs/304-infrastructure-migration.md
rm docs/305-production-tuning.md
```

In `docs/runbooks/`, most files are AWS-specific:

```bash
# Delete AWS-specific runbooks:
rm docs/runbooks/backup-restore.md
rm docs/runbooks/bootstrap-and-migrations.md
rm docs/runbooks/database-migration-failure.md
rm docs/runbooks/deployment-rollback.md
rm docs/runbooks/disaster-recovery.md
rm docs/runbooks/operational-readiness.md
rm docs/runbooks/orphaned-preview-schema.md
rm docs/runbooks/pipeline-retrigger.md
rm docs/runbooks/preview-shared-rds.md
rm docs/runbooks/rds-connectivity.md
```

These runbooks are not AWS-specific and may still be useful if you use a different cloud:

- `docs/runbooks/app-secret-rotation.md` — application secret rotation (generic)
- `docs/runbooks/database-grants.md` — PostgreSQL role grant conventions (keep if using any
  PostgreSQL-compatible engine)

**ADR-003 (`docs/adr/003-infrastructure.md`)** covers the AWS ECS Fargate decision. Update
it to reflect the change:

- If _removing_ cloud infrastructure entirely: change `**Status:** Accepted` to
  `**Status:** Deprecated` and add a note that the AWS infrastructure was removed. Update
  the `Status` column for ADR-003 in `docs/adr/README.md`.
- If _replacing_ with another cloud provider: create a new ADR documenting the new platform
  decision, change `**Status:** Accepted` to `**Status:** Superseded` in ADR-003 with a
  reference to the new ADR, and update `docs/adr/README.md` accordingly.

---

## Alternative cloud provider

If you are replacing AWS with a different platform rather than removing cloud infrastructure
entirely, delete only the AWS-specific Terraform modules and replace them:

| Platform             | Equivalent to replace                         |
| -------------------- | --------------------------------------------- |
| Google Cloud Run     | ECS task definition + service + ALB rule      |
| Azure Container Apps | ECS + ALB                                     |
| fly.io               | ECS + ALB + ECR (fly.io has its own registry) |
| Render / Railway     | ECS + ALB + ECR + RDS                         |

The `bootstrap/` S3+DynamoDB state backend can be replaced with the equivalent for your
provider (GCS bucket, Azure Storage Account, Terraform Cloud, etc.).
