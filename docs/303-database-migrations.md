# 303 — Database Migrations: Infrastructure and Security Model

This document covers the database security model, credential tier separation,
SSM parameter layout, ECS task definitions for bootstrapping and running
migrations, the deploy sequence, and the preview shared-RDS setup.

For the developer-facing view (writing migration files,
`grantTableLevelPrivileges()`, running migrations locally), see
`202-database-migrations.md`.

---

## Security model

The project uses three credential tiers for PostgreSQL access, each scoped to a
distinct ECS task type.

| Credential | User          | ECS task       | Privileges                                   |
| ---------- | ------------- | -------------- | -------------------------------------------- |
| Master     | `rds_master`  | Bootstrap only | Superuser — create roles, own schemas        |
| Admin      | `admin_<env>` | Migration only | CREATE/DROP/ALTER TABLE, GRANT, schema owner |
| App        | `app_<env>`   | ECS service    | SELECT/INSERT/UPDATE per table; no DDL       |

The master user is only used during the bootstrap step. After the initial
cluster setup it should be rotated or its SSM access revoked from CI.

### Security groups

Two separate security groups gate RDS access. The RDS SG has two ingress rules:

```
ecs_migration_sg → RDS :5432   (admin and master credentials — one-off tasks)
ecs_app_sg       → RDS :5432   (app credentials — ECS service replicas)
```

`ecs_migration_sg` is **never attached to the ECS service**. It is attached only
to ephemeral `aws ecs run-task` invocations for bootstrap and migration tasks.
This is the AWS-equivalent of "only connectable from the database host itself" —
the network-level invariant that prevents application bugs from accessing DDL
credentials.

---

## SSM parameter structure

One set of parameters per environment. Preview uses a single shared set (see
[Preview environment](#preview-environment)).

```
/{project}/production/DATABASE_URL         — app user DSN (read by ECS service)
/{project}/production/ADMIN_DATABASE_URL   — admin user DSN (read by migrate task)
/{project}/production/MASTER_DATABASE_URL  — master DSN (read by bootstrap task)
/{project}/production/ADMIN_DB_PASSWORD    — admin password (read by bootstrap to CREATE ROLE)
/{project}/production/APP_DB_PASSWORD      — app password (read by bootstrap to CREATE ROLE)

/{project}/staging/DATABASE_URL
/{project}/staging/ADMIN_DATABASE_URL
/{project}/staging/MASTER_DATABASE_URL
/{project}/staging/ADMIN_DB_PASSWORD
/{project}/staging/APP_DB_PASSWORD

/{project}/preview/DATABASE_URL            — shared app DSN, no schema suffix
/{project}/preview/ADMIN_DATABASE_URL      — shared admin DSN, no schema suffix
/{project}/preview/MASTER_DATABASE_URL     — shared master DSN
/{project}/preview/ADMIN_DB_PASSWORD
/{project}/preview/APP_DB_PASSWORD

/{project}/preview-{N}/DATABASE_URL        — per-PR app DSN with search_path suffix
/{project}/preview-{N}/ADMIN_DATABASE_URL  — per-PR admin DSN with search_path suffix
```

All parameters are `SecureString` (KMS-encrypted). IAM task execution roles have
`ssm:GetParameter` scoped only to the parameters each role needs.

DSN format follows Doctrine's `DATABASE_URL` convention:

```
postgresql://user:password@host:5432/app?serverVersion=18&charset=utf8
```

For preview, the per-PR DSNs append a `search_path` option:

```
postgresql://...&options=--search_path%3Dpreview_42
```

---

## IAM execution roles

Three execution roles are created per environment by the ECS module. Each role
has `ssm:GetParameter` access scoped to exactly the parameters it needs.

| Role                       | Can read                                                      |
| -------------------------- | ------------------------------------------------------------- |
| `app_task_execution`       | `DATABASE_URL`, `APP_SECRET`                                  |
| `migration_task_execution` | `ADMIN_DATABASE_URL`                                          |
| `bootstrap_task_execution` | `MASTER_DATABASE_URL`, `ADMIN_DB_PASSWORD`, `APP_DB_PASSWORD` |

The app execution role cannot read admin or master credentials. The migration
role cannot read master credentials. Granting the wrong role access to the wrong
SSM parameter would be a Terraform change visible in code review.

---

## ECS task definitions

### Bootstrap task

- **Image:** `public.ecr.aws/docker/library/postgres:16-alpine`
- **Command:** overridden at `aws ecs run-task` time — the default command in
  the task definition is a placeholder
- **Secrets:** `MASTER_DATABASE_URL`, `ADMIN_DB_PASSWORD`, `APP_DB_PASSWORD`
- **Env vars:** `ADMIN_DB_USERNAME`, `APP_DB_USERNAME`, `DB_SCHEMA`
- **SG:** `ecs_migration_sg`

The workflow base64-encodes `infra/scripts/db-bootstrap.sql` and passes it as a
`SQL_B64` environment override. The bootstrap container decodes and pipes it to
`psql`. This avoids embedding the SQL file in the task definition and allows the
script to be updated by changing the file in git, not the task definition.

### Migrate task

- **Image:** same application image as the ECS service
- **Command:**
  `["php", "bin/console", "doctrine:migrations:migrate", "--no-interaction"]`
- **Secrets:** `DATABASE_URL` (reads from `ADMIN_DATABASE_URL` SSM param)
- **Env vars:** `APP_DB_USER`, `DB_SCHEMA`
- **SG:** `ecs_migration_sg`

The migration task uses the **admin user DSN** under the `DATABASE_URL` env var
name. Doctrine does not know it is connecting as an admin user — it just uses
`DATABASE_URL`. The admin user has the DDL privileges Doctrine needs to run
schema changes.

### App task (ECS service)

- **Image:** same application image
- **Command:** default image entrypoint (FrankenPHP)
- **Secrets:** `DATABASE_URL` (reads from app-user SSM param), `APP_SECRET`
- **Env vars:** runtime configuration
- **SG:** `ecs_app_sg` (never `ecs_migration_sg`)

---

## User and schema bootstrap (`infra/scripts/db-bootstrap.sql`)

The bootstrap script is idempotent — safe to re-run on every deploy. It:

1. Creates `admin_<env>` role if not exists (using `format('%I', '%L')` for safe
   escaping)
2. Creates `app_<env>` role if not exists
3. Grants `CONNECT` on the database to both roles
4. For production/staging: transfers ownership of the `public` schema to
   `admin_<env>`
5. For preview: creates `preview_N` schema owned by `admin_preview`
6. Grants `USAGE` on the schema to `app_<env>`
7. Sets `ALTER DEFAULT PRIVILEGES` so future tables are accessible to
   `app_<env>`

Invoked as:

```bash
psql "$MASTER_DATABASE_URL" \
  -v admin_user="$ADMIN_DB_USERNAME" \
  -v admin_password="$ADMIN_DB_PASSWORD" \
  -v app_user="$APP_DB_USERNAME" \
  -v app_password="$APP_DB_PASSWORD" \
  -v schema_name="$DB_SCHEMA" \
  -f ops/infra/scripts/db-bootstrap.sql
```

All substitution variables use psql's `:'variable'` syntax inside `DO $$`
blocks. The script never interpolates shell variables — the workflow passes
values as `psql -v` variables only.

---

## Deploy sequence

Every environment deploy (staging, production, preview) follows this order after
`terraform apply`:

```
1. terraform apply          — infrastructure is current; task definitions are registered
2. run-task: bootstrap      — create/update roles and schema (master credentials)
3. wait: bootstrap exit 0   — workflow blocks until the task stops; exit non-zero aborts
4. run-task: migrate        — doctrine:migrations:migrate (admin credentials)
5. wait: migrate exit 0     — workflow blocks; exit non-zero aborts — service NOT updated
6. update ECS service       — aws ecs update-service with the new task definition ARN
7. wait: service stable     — workflow blocks until all replicas are RUNNING
```

Step 5 failure is the safety gate: if a migration fails, the ECS service update
is not triggered. Existing tasks continue serving traffic on the previous
schema.

The ECS service has `lifecycle { ignore_changes = [task_definition] }` in
Terraform so that `terraform apply` does not roll out a new image before
migrations have passed.

### run-task network configuration

Bootstrap and migrate tasks always run with:

- **Subnets:** public subnets from the shared networking state
- **Security group:** `ecs_migration_sg` (not `ecs_app_sg`)
- **Assign public IP:** `ENABLED` (required because tasks run in public subnets
  with no NAT gateway; ECR and SSM are reached via the internet route)

---

## Preview environment

### Shared RDS

All preview PRs share a single `db.t4g.micro` RDS instance provisioned by
`infra/environments/preview-shared/`. Data isolation is achieved via a
PostgreSQL schema per PR (`preview_N`), not a separate RDS instance.

Cost: ~$14/month flat versus ~$1.40/PR for dedicated instances.

| Resource      | Value                                   |
| ------------- | --------------------------------------- |
| RDS instance  | one shared `db.t4g.micro`               |
| Schema per PR | `preview_N` (N = PR number)             |
| App user      | `app_preview` (shared across all PRs)   |
| Admin user    | `admin_preview` (shared across all PRs) |
| `search_path` | set via DSN `?options=` at deploy time  |

### Deploying the shared preview RDS

The shared RDS is provisioned once locally during Phase 4 of the project setup
(see `docs/001-project-setup.md`, steps 4.5–4.6). There is no GitHub Actions
workflow for this — changes are applied with `terraform apply` from
`infra/environments/preview-shared/` using local AWS credentials.

Terraform state is stored at `preview-shared/terraform.tfstate` in the S3 state
bucket. Per-PR workspaces read this state via `terraform_remote_state` to obtain
shared SSM parameter ARNs. For future infrastructure changes (instance resize,
PostgreSQL version upgrade), see the
[preview shared RDS runbook](runbooks/preview-shared-rds.md).

Re-run this workflow only when the shared RDS needs an infrastructure change
(e.g., instance size, PostgreSQL version). Do not destroy and re-provision this
workspace between PRs — the RDS instance is shared and persistent.

### Per-PR schema lifecycle

```
PR opened / preview label added
  → bootstrap task creates schema preview_N
  → migrate task runs against preview_N schema
  → ECS service is updated with per-PR IMAGE_URI and search_path DSN

PR updated / new commit pushed
  → same sequence; bootstrap is idempotent, migrate is additive

PR closed
  → bootstrap task drops schema preview_N CASCADE
  → terraform destroy removes per-PR ECS service, ALB rule, DNS record, SSM params
```

### Per-PR SSM params

`infra/environments/preview/main.tf` reads the shared base DSNs from SSM (with
decryption) and creates per-PR params that append the schema search path:

```
/{project}/preview-{N}/DATABASE_URL       = shared_base + &options=--search_path%3Dpreview_N
/{project}/preview-{N}/ADMIN_DATABASE_URL = admin_base  + &options=--search_path%3Dpreview_N
```

These per-PR params are managed by the per-PR Terraform workspace and are
destroyed by `terraform destroy` when the PR closes.

---

## Auditing grants

`infra/scripts/db-show-grants.sh` queries the live database state and shows what
the app user can do across all tables in the schema:

```bash
# Connect as admin to production and list all grants for the app user
ops/infra/scripts/db-show-grants.sh production

# Staging
ops/infra/scripts/db-show-grants.sh staging

# Preview (connects to the shared RDS; lists grants for preview_N schema)
ops/infra/scripts/db-show-grants.sh preview
```

The script reads `ADMIN_DATABASE_URL` from SSM. It requires AWS credentials with
`ssm:GetParameter` access to `/{project}/{env}/ADMIN_DATABASE_URL`.

Use this to confirm that:

- Every table has the expected grants after a migration
- No table has `DELETE` unless it was intentionally granted
- No grants exist for tables that were dropped

---

## Cross-references

- `202-database-migrations.md` — developer guide: writing migration files,
  `grantTableLevelPrivileges()`, running migrations locally
- `runbooks/` — remediation for
  [failed migrations](runbooks/database-migration-failure.md),
  [manually running bootstrap or migrate tasks](runbooks/bootstrap-and-migrations.md),
  [orphaned preview schemas](runbooks/orphaned-preview-schema.md)
- `301-infrastructure.md` — overall Terraform module structure
- `infra/scripts/db-bootstrap.sql` — idempotent bootstrap script (source of
  truth for role and schema creation)
- `infra/scripts/db-show-grants.sh` — live grant audit
- `tasks/DB_MIGRATION.md` — original design document and rationale
