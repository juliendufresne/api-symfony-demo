# Updating Preview Shared RDS Infrastructure

## Symptom

The shared preview RDS needs an infrastructure change that cannot wait for a
natural code deploy, for example:

- PostgreSQL major version upgrade
- Instance class resize (`db.t4g.micro` → `db.t4g.small`)
- Storage configuration change

## Cause

Unlike staging and production (where `terraform apply` runs on every deploy),
the preview-shared workspace has no automatic trigger. Changes to
`infra/environments/preview-shared/` must be applied manually.

## Resolution

**Prerequisites:** local AWS credentials with sufficient IAM permissions and the
Terraform state bucket/lock table values from Phase 1.

```bash
cd infra/environments/preview-shared

terraform init \
  -backend-config="bucket=<TF_STATE_BUCKET>" \
  -backend-config="key=preview-shared/terraform.tfstate" \
  -backend-config="dynamodb_table=<TF_LOCK_TABLE>" \
  -backend-config="region=<aws_region>"

terraform apply \
  -var="project_name=<project>" \
  -var="aws_region=<aws_region>" \
  -var="tf_state_bucket=<TF_STATE_BUCKET>" \
  -var="admin_db_password=<ADMIN_PASSWORD_PREVIEW>" \
  -var="app_db_password=<APP_PASSWORD_PREVIEW>"
```

The master password (`db_password`) is not required — `ignore_changes` on the
RDS instance and `MASTER_DATABASE_URL` SSM parameter prevents any modification
on subsequent applies.

> [!NOTE]<br> If the change destroys and re-creates the RDS instance (e.g. a
> major version upgrade that AWS cannot perform in-place), you will need to
> re-run the full Phase 4.5–4.6 bootstrap locally with the master password,
> since all database roles will have been lost with the old instance.
