# New project setup

This guide is for the **tech lead or lead DevOps** bootstrapping a brand-new
project from this repository. Follow every phase in order. When you reach the
end, infrastructure is provisioned, CI is green, and staging is live.

If you are a developer joining an existing project, see
[101-dev-setup.md](./101-dev-setup.md) instead.

## Overview

| Phase                       | Content                                              | Who         | Time   |
| --------------------------- | ---------------------------------------------------- | ----------- | ------ |
| 1. Infrastructure bootstrap | S3 state, DynamoDB lock, GitHub Actions IAM role     | Lead DevOps | 15 min |
| 2. ACM certificate          | Wildcard TLS cert, DNS validation via Cloudflare     | Lead DevOps | 10 min |
| 3. Cloudflare               | Zone IDs, API token                                  | Lead DevOps | 5 min  |
| 4. Shared infrastructure    | VPC, ALB, ECR                                        | Lead DevOps | 15 min |
| 5. Environment provisioning | Staging, production, preview-shared infra + DB users | Lead DevOps | 30 min |
| 6. GitHub configuration     | Environments, secrets, variables                     | Tech lead   | 20 min |
| 7. Repository & first push  | Commit and push, verify CI                           | Tech lead   | 10 min |

**Before you start**, confirm these are in place on your workstation:

- AWS CLI v2 configured with admin credentials (`aws sts get-caller-identity`
  should return your account ID without error)
- Terraform ≥ 1.5 (`terraform version`)
- A Cloudflare account with your production and staging DNS zones already active
  — log in to [dash.cloudflare.com](https://dash.cloudflare.com) and confirm
  each zone's status is **Active**

## Phase 1 — Infrastructure bootstrap

The bootstrap creates the S3 bucket used to store all subsequent Terraform
states, the DynamoDB table used to lock that state, and the IAM role that GitHub
Actions will assume via OIDC. Run this exactly once.

### 1.1 Apply bootstrap

```bash
cd infra/bootstrap
terraform init
terraform apply \
  -var="aws_region=<region>" \
  -var="project_name=<project>" \
  -var="github_owner=<org-or-username>" \
  -var="github_repo=<repo-name>"
```

Replace the variables:

| Variable       | Example     | Description                                                                                 |
| -------------- | ----------- | ------------------------------------------------------------------------------------------- |
| `aws_region`   | `eu-west-1` | AWS region for all resources                                                                |
| `project_name` | `my-api`    | Short name prefixed on every AWS resource. Use lowercase letters, digits, and hyphens only. |
| `github_owner` | `acme`      | Your GitHub organisation name or personal username                                          |
| `github_repo`  | `my-api`    | The repository name you will create in Phase 7                                              |

### 1.2 Record bootstrap outputs

```bash
terraform output
```

Copy these three values — you will need them in Phase 6:

| Output                    | GitHub secret / variable     |
| ------------------------- | ---------------------------- |
| `state_bucket_name`       | `TF_STATE_BUCKET` (variable) |
| `lock_table_name`         | `TF_LOCK_TABLE` (variable)   |
| `github_actions_role_arn` | `AWS_ROLE_ARN` (secret)      |

### 1.3 Store the bootstrap state file

`infra/bootstrap/terraform.tfstate` uses local state — it is gitignored and
never uploaded to S3. If it is lost you will need `terraform import` to
re-associate existing resources.

Store this file in a safe, private location: a shared team drive, a private
repository, or a password manager. Do this before continuing.

## Phase 2 — ACM certificate

The shared infrastructure requires a pre-validated wildcard TLS certificate for
your staging/dev domain (e.g. `*.devdomain.com`). Create and validate it now so
it is ready when Terraform runs.

### 2.1 Request the certificate

1. Open the
   [AWS Certificate Manager console](https://console.aws.amazon.com/acm) and
   confirm the region in the top-right dropdown matches your `aws_region` from
   Phase 1.
2. Click **Request** → **Request a public certificate** → **Next**.
3. Under **Fully qualified domain name**, enter `*.<dev-domain>` (e.g.
   `*.devdomain.com`). Click **Add another name to this certificate** and also
   add the apex domain `<dev-domain>` (e.g. `devdomain.com`).
4. Select **DNS validation** → click **Request**.
5. The certificate appears in the list with status **Pending validation**. Click
   the certificate ID.

### 2.2 Validate via Cloudflare DNS

On the certificate detail page, expand the domain rows. Each row shows a **CNAME
name** and **CNAME value** that must be added as a DNS record.

For each domain listed:

1. Open [dash.cloudflare.com](https://dash.cloudflare.com) → select your domain
   → click **DNS** → **Records** → **Add record**.
2. Type: **CNAME**
3. Name: paste the **CNAME name** from ACM (strip the trailing `.` and your
   domain suffix — Cloudflare adds it automatically)
4. Target: paste the **CNAME value** from ACM (strip the trailing `.`)
5. Proxy status: **DNS only** (gray cloud, not orange)
6. Click **Save**.

Repeat for each domain entry. Validation typically completes within 5 minutes.
Refresh the ACM page until the status shows **Issued**.

### 2.3 Record the certificate ARN

On the certificate detail page, copy the **ARN** shown at the top. It looks
like:

```
arn:aws:acm:eu-west-1:123456789012:certificate/xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
```

You will need this value in Phase 4 as the `acm_certificate_arn` Terraform variable.

## Phase 3 — Cloudflare

While you are logged in to the Cloudflare dashboard, collect the credentials
that Terraform needs to manage DNS records.

### 3.1 Find your zone IDs

You need the zone ID for your staging/dev domain and for your production domain.

For each domain:

1. Open [dash.cloudflare.com](https://dash.cloudflare.com) → select the domain.
2. On the **Overview** page, scroll down the right sidebar to the **API**
   section.
3. Copy the **Zone ID**.

### 3.2 Create an API token

1. Go to [dash.cloudflare.com](https://dash.cloudflare.com) → click your avatar
   → **My Profile** → **API Tokens** → **Create Token**.
2. Click **Use template** next to **Edit zone DNS**.
3. Under **Zone Resources**, set the scope to **Include** → **All zones** (or
   restrict to your specific zones if you prefer).
4. Click **Continue to summary** → **Create Token**.
5. Copy the token — it is shown only once.

You will need both the zone IDs and this token in Phases 5 and 6.

## Phase 4 — Shared infrastructure

The shared infrastructure module creates the VPC, ALB, ECR repository, and RDS
PostgreSQL instance used by all environments. Apply it locally from your DevOps
workstation. For subsequent changes after the initial setup, see
[301-infrastructure.md](./301-infrastructure.md#infrastructure-change-workflow).

### 4.1 Apply shared infrastructure

```bash
cd infra/main
terraform init \
  -backend-config="bucket=<TF_STATE_BUCKET>" \
  -backend-config="key=main/terraform.tfstate" \
  -backend-config="dynamodb_table=<TF_LOCK_TABLE>" \
  -backend-config="region=<aws_region>"

terraform apply \
  -var="project_name=<project>" \
  -var="aws_region=<aws_region>" \
  -var="acm_certificate_arn=<ACM_CERTIFICATE_ARN>" \
  -var="production_domain=<production-domain>" \
  -var="dev_domain=<dev-domain>"
```

Replace the placeholders with the values collected in previous phases:

| Placeholder           | Example                  | Source                       |
| --------------------- | ------------------------ | ---------------------------- |
| `TF_STATE_BUCKET`     | `my-api-terraform-state` | Phase 1.2                    |
| `TF_LOCK_TABLE`       | `my-api-terraform-locks` | Phase 1.2                    |
| `aws_region`          | `eu-west-1`              | Phase 1.1                    |
| `project_name`        | `my-api`                 | Phase 1.1                    |
| `ACM_CERTIFICATE_ARN` | `arn:aws:acm:...`        | Phase 2.3                    |
| `production_domain`   | `domain.com`             | Your production apex domain  |
| `dev_domain`          | `devdomain.com`          | Your staging/dev apex domain |

The `terraform apply` takes approximately 10–15 minutes (RDS provisioning is the
slowest step). When complete, record the `ecr_repository_url` output:

```bash
terraform output ecr_repository_url
```

It looks like `123456789012.dkr.ecr.eu-west-1.amazonaws.com/my-api`. The registry
URL (the part before `/my-api`) is supplied automatically to workflows by the
`amazon-ecr-login` action output — you do not need to store it as a GitHub
variable.

## Phase 5 — Environment provisioning and database bootstrap

This phase provisions staging, production, and preview-shared infrastructure
locally and creates the PostgreSQL roles before any code is pushed to GitHub.
The master password (`rds_master`) is used only here — it is stored in SSM
Parameter Store by Terraform and never placed in GitHub secrets.

> [!NOTE]<br> CI runs `terraform apply` on every deployment without the master
> password. `ignore_changes` on the RDS instance `password` field and the
> `MASTER_DATABASE_URL` SSM parameter value ensures those resources are never
> touched after this phase.

> [!TIP]<br> Generate a unique password for each variable using
> `openssl rand -base64 128 | tr '+/' '-_' | tr -d '=' | head -c 64``. Store every password in your team vault **before** running `terraform
> apply` — once Terraform writes them to SSM Parameter Store, you will not need
> them again for day-to-day operations, but losing them means a manual recovery
> via SSM.

### 5.1 Apply preview-shared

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
  -var="db_password=<MASTER_PASSWORD_PREVIEW>" \
  -var="admin_db_password=<ADMIN_PASSWORD_PREVIEW>" \
  -var="app_db_password=<APP_PASSWORD_PREVIEW>"
```

Replace the placeholders with the values collected in previous phases:

| Placeholder               | Example                  | Source                                 |
| ------------------------- | ------------------------ | -------------------------------------- |
| `TF_STATE_BUCKET`         | `my-api-terraform-state` | Phase 1.2 — `state_bucket_name` output |
| `TF_LOCK_TABLE`           | `my-api-terraform-locks` | Phase 1.2 — `lock_table_name` output   |
| `aws_region`              | `eu-west-1`              | Phase 1.1                              |
| `project`                 | `my-api`                 | Phase 1.1                              |
| `MASTER_PASSWORD_PREVIEW` | _(secure random)_        | Generate and store in your team vault  |
| `ADMIN_PASSWORD_PREVIEW`  | _(secure random)_        | Generate and store in your team vault  |
| `APP_PASSWORD_PREVIEW`    | _(secure random)_        | Generate and store in your team vault  |

### 5.2 Bootstrap preview-shared database

The preview-shared workspace provisions its own dedicated bootstrap cluster and
task definition for this step. Both are idle after the initial run (no ongoing
cost).

```bash
# Still in infra/environments/preview-shared
CLUSTER=$(terraform output -raw bootstrap_cluster_name)
BOOTSTRAP_TASK_DEF=$(terraform output -raw bootstrap_task_definition_arn)
SUBNETS=$(terraform output -raw public_subnet_ids_csv)
MIGRATION_SG=$(terraform output -raw ecs_migration_sg_id)

SQL_B64=$(base64 -w0 ../../../infra/scripts/db-bootstrap.sql)
BOOTSTRAP_CMD='echo "$SQL_B64" | base64 -d | psql "$MASTER_DATABASE_URL" -v ON_ERROR_STOP=1 -v admin_user="$ADMIN_DB_USERNAME" -v admin_password="$ADMIN_DB_PASSWORD" -v app_user="$APP_DB_USERNAME" -v app_password="$APP_DB_PASSWORD" -v schema_name="$DB_SCHEMA" -v grant_create_db="$GRANT_CREATE_DB"'

OVERRIDES=$(jq -n \
  --arg sql_b64 "$SQL_B64" \
  --arg cmd "$BOOTSTRAP_CMD" \
  '{containerOverrides:[{name:"bootstrap",command:["/bin/sh","-c",$cmd],environment:[{name:"SQL_B64",value:$sql_b64},{name:"DB_SCHEMA",value:"public"},{name:"GRANT_CREATE_DB",value:"on"}]}]}')

TASK_ARN=$(aws ecs run-task \
  --cluster "$CLUSTER" \
  --task-definition "$BOOTSTRAP_TASK_DEF" \
  --launch-type FARGATE \
  --network-configuration "awsvpcConfiguration={subnets=[$SUBNETS],securityGroups=[$MIGRATION_SG],assignPublicIp=ENABLED}" \
  --overrides "$OVERRIDES" \
  --query 'tasks[0].taskArn' \
  --output text)

aws ecs wait tasks-stopped --cluster "$CLUSTER" --tasks "$TASK_ARN"

EXIT=$(aws ecs describe-tasks --cluster "$CLUSTER" --tasks "$TASK_ARN" \
  --query 'tasks[0].containers[0].exitCode' --output text)
[[ "$EXIT" == "0" ]] || { echo "Bootstrap failed (exit $EXIT)"; exit 1; }
echo "Preview-shared bootstrap complete."
```

Note `GRANT_CREATE_DB=on` — this grants `admin_preview` the `CREATE ON DATABASE`
privilege. Every subsequent PR deployment creates its `preview_N` schema using
only `admin_preview` credentials, without ever needing the master user.

### 5.3 Apply staging

```bash
cd infra/environments/staging
terraform init \
  -backend-config="bucket=<TF_STATE_BUCKET>" \
  -backend-config="key=staging/terraform.tfstate" \
  -backend-config="dynamodb_table=<TF_LOCK_TABLE>" \
  -backend-config="region=<aws_region>"

terraform apply \
  -var="project_name=<project>" \
  -var="aws_region=<aws_region>" \
  -var="tf_state_bucket=<TF_STATE_BUCKET>" \
  -var="dev_domain=<dev_domain>" \
  -var="db_password=<MASTER_PASSWORD_STAGING>" \
  -var="admin_db_password=<ADMIN_PASSWORD_STAGING>" \
  -var="app_db_password=<APP_PASSWORD_STAGING>" \
  -var="cloudflare_api_token=<CLOUDFLARE_API_TOKEN>" \
  -var="cloudflare_zone_id=<CLOUDFLARE_ZONE_ID_DEV>" \
  -var="image_uri=public.ecr.aws/docker/library/postgres:18-alpine" \
  -var="replica_count=0"
```

Replace the placeholders with the values collected in previous phases:

| Placeholder               | Example                     | Source                                   |
| ------------------------- | --------------------------- | ---------------------------------------- |
| `TF_STATE_BUCKET`         | `my-api-terraform-state`    | Phase 1.2 — `state_bucket_name` output   |
| `TF_LOCK_TABLE`           | `my-api-terraform-locks`    | Phase 1.2 — `lock_table_name` output     |
| `aws_region`              | `eu-west-1`                 | Phase 1.1                                |
| `project`                 | `my-api`                    | Phase 1.1                                |
| `dev_domain`              | `devdomain.com`             | Phase 4.1 — your staging/dev apex domain |
| `MASTER_PASSWORD_STAGING` | _(secure random)_           | Generate and store in your team vault    |
| `ADMIN_PASSWORD_STAGING`  | _(secure random)_           | Generate and store in your team vault    |
| `APP_PASSWORD_STAGING`    | _(secure random)_           | Generate and store in your team vault    |
| `CLOUDFLARE_API_TOKEN`    | _(token string)_            | Phase 3.2                                |
| `CLOUDFLARE_ZONE_ID_DEV`  | _(32-character hex string)_ | Phase 3.1 — zone ID for your dev domain  |

`image_uri` is a placeholder — CI replaces it with the real ECR image on first
push. `replica_count=0` keeps the ECS service idle until the real image is
deployed.

### 5.4 Bootstrap staging database

This creates the `admin_staging` and `app_staging` roles and transfers ownership
of the `public` schema to `admin_staging`.

```bash
# Still in infra/environments/staging
CLUSTER=$(terraform output -raw ecs_cluster_name)
BOOTSTRAP_TASK_DEF=$(terraform output -raw bootstrap_task_definition_arn)
SUBNETS=$(terraform output -raw public_subnet_ids_csv)
MIGRATION_SG=$(terraform output -raw ecs_migration_sg_id)

SQL_B64=$(base64 -w0 ../../../infra/scripts/db-bootstrap.sql)
BOOTSTRAP_CMD='echo "$SQL_B64" | base64 -d | psql "$MASTER_DATABASE_URL" -v ON_ERROR_STOP=1 -v admin_user="$ADMIN_DB_USERNAME" -v admin_password="$ADMIN_DB_PASSWORD" -v app_user="$APP_DB_USERNAME" -v app_password="$APP_DB_PASSWORD" -v schema_name="$DB_SCHEMA" -v grant_create_db="$GRANT_CREATE_DB"'

OVERRIDES=$(jq -n \
  --arg sql_b64 "$SQL_B64" \
  --arg cmd "$BOOTSTRAP_CMD" \
  '{containerOverrides:[{name:"bootstrap",command:["/bin/sh","-c",$cmd],environment:[{name:"SQL_B64",value:$sql_b64},{name:"DB_SCHEMA",value:"public"},{name:"GRANT_CREATE_DB",value:"off"}]}]}')

TASK_ARN=$(aws ecs run-task \
  --cluster "$CLUSTER" \
  --task-definition "$BOOTSTRAP_TASK_DEF" \
  --launch-type FARGATE \
  --network-configuration "awsvpcConfiguration={subnets=[$SUBNETS],securityGroups=[$MIGRATION_SG],assignPublicIp=ENABLED}" \
  --overrides "$OVERRIDES" \
  --query 'tasks[0].taskArn' \
  --output text)

aws ecs wait tasks-stopped --cluster "$CLUSTER" --tasks "$TASK_ARN"

EXIT=$(aws ecs describe-tasks --cluster "$CLUSTER" --tasks "$TASK_ARN" \
  --query 'tasks[0].containers[0].exitCode' --output text)
[[ "$EXIT" == "0" ]] || { echo "Bootstrap failed (exit $EXIT)"; exit 1; }
echo "Staging bootstrap complete."
```

### 5.5 Apply production

```bash
cd ../../environments/production
terraform init \
  -backend-config="bucket=<TF_STATE_BUCKET>" \
  -backend-config="key=production/terraform.tfstate" \
  -backend-config="dynamodb_table=<TF_LOCK_TABLE>" \
  -backend-config="region=<aws_region>"

terraform apply \
  -var="project_name=<project>" \
  -var="aws_region=<aws_region>" \
  -var="tf_state_bucket=<TF_STATE_BUCKET>" \
  -var="domain=<production_domain>" \
  -var="db_password=<MASTER_PASSWORD_PRODUCTION>" \
  -var="admin_db_password=<ADMIN_PASSWORD_PRODUCTION>" \
  -var="app_db_password=<APP_PASSWORD_PRODUCTION>" \
  -var="cloudflare_api_token=<CLOUDFLARE_API_TOKEN>" \
  -var="cloudflare_zone_id=<CLOUDFLARE_ZONE_ID_PROD>" \
  -var="image_uri=public.ecr.aws/docker/library/postgres:16-alpine" \
  -var="replica_count=0"
```

Replace the placeholders with the values collected in previous phases:

| Placeholder                  | Example                     | Source                                         |
| ---------------------------- | --------------------------- | ---------------------------------------------- |
| `TF_STATE_BUCKET`            | `my-api-terraform-state`    | Phase 1.2 — `state_bucket_name` output         |
| `TF_LOCK_TABLE`              | `my-api-terraform-locks`    | Phase 1.2 — `lock_table_name` output           |
| `aws_region`                 | `eu-west-1`                 | Phase 1.1                                      |
| `project`                    | `my-api`                    | Phase 1.1                                      |
| `production_domain`          | `domain.com`                | Your production apex domain                    |
| `MASTER_PASSWORD_PRODUCTION` | _(secure random)_           | Generate and store in your team vault          |
| `ADMIN_PASSWORD_PRODUCTION`  | _(secure random)_           | Generate and store in your team vault          |
| `APP_PASSWORD_PRODUCTION`    | _(secure random)_           | Generate and store in your team vault          |
| `CLOUDFLARE_API_TOKEN`       | _(token string)_            | Phase 3.2                                      |
| `CLOUDFLARE_ZONE_ID_PROD`    | _(32-character hex string)_ | Phase 3.1 — zone ID for your production domain |

`image_uri` is a placeholder — CI replaces it with the real ECR image on first
push. `replica_count=0` keeps the ECS service idle until the real image is
deployed.

### 5.6 Bootstrap production database

Repeat the bootstrap command from step 5.4, substituting the production
Terraform directory and using the production passwords. `GRANT_CREATE_DB`
remains `off` for production.

### 5.7 Record and store master passwords

Store each master password (`MASTER_PASSWORD_STAGING`,
`MASTER_PASSWORD_PRODUCTION`, `MASTER_PASSWORD_PREVIEW`) in a secure location
(team password manager, private secrets vault) separate from your GitHub
secrets. They are not used by CI and are not needed again unless you destroy and
re-provision an RDS instance from scratch.

| Credential                   | Where it lives   | Used by               |
| ---------------------------- | ---------------- | --------------------- |
| `MASTER_PASSWORD_STAGING`    | SSM + your vault | Manual bootstrap only |
| `MASTER_PASSWORD_PRODUCTION` | SSM + your vault | Manual bootstrap only |
| `MASTER_PASSWORD_PREVIEW`    | SSM + your vault | Manual bootstrap only |
| `ADMIN_PASSWORD_*`           | SSM only         | CI migration tasks    |
| `APP_PASSWORD_*`             | SSM only         | ECS service           |

### 5.8 Verify database access

Before the first production deploy, confirm the `dbconsole` task works end-to-end
following the steps in [docs/runbooks/rds-connectivity.md](./runbooks/rds-connectivity.md).
This verifies that the ECS Exec audit logging path is working and that `admin_<env>`
can connect to the database.

## Phase 6 — GitHub configuration

All GitHub configurations — environments, secrets, and variables — can be
applied before any code is pushed. The repository must exist on GitHub (create
it now if you have not already: **GitHub.com → New repository**, private, no
README, no .gitignore, no license).

### 6.1 Create GitHub environments

Go to your repository on GitHub → **Settings** → **Environments** → **New
environment** for each of the following:

| Environment           | Deployment branches | Required reviewers            |
| --------------------- | ------------------- | ----------------------------- |
| `repository-settings` | `main` only         | none                          |
| `infrastructure`      | `main` only         | tech lead or lead DevOps      |
| `staging`             | `main` only         | none                          |
| `production`          | `main` only         | tech lead or senior developer |
| `preview`             | All branches        | none                          |

For each environment: click **New environment**, enter the name, click
**Configure environment**, set **Deployment branches** as shown (use **Selected
branches** → `main` for the first four; leave **All branches** for `preview`
since PRs come from feature branches), then add reviewers if required.

#### 6.1.1 Set environment variables

After creating the `staging`, `preview`, and `production` environments, open
**Settings → Environments → `<name>` → Environment variables** and add the
following for each:

| Environment  | Variable             | Value                                           |
| ------------ | -------------------- | ----------------------------------------------- |
| `staging`    | `CLOUDFLARE_ZONE_ID` | Zone ID for your dev/staging domain (Phase 3.1) |
| `staging`    | `REPLICA_COUNT`      | e.g. `1` (optional — workflow defaults to 1)    |
| `preview`    | `CLOUDFLARE_ZONE_ID` | Zone ID for your dev/staging domain (Phase 3.1) |
| `preview`    | `REPLICA_COUNT`      | e.g. `1` (optional — workflow defaults to 1)    |
| `production` | `CLOUDFLARE_ZONE_ID` | Zone ID for your production domain (Phase 3.1)  |
| `production` | `REPLICA_COUNT`      | e.g. `3` (optional — workflow defaults to 1)    |

These variables are scoped to each environment. The workflow references them via
`vars.CLOUDFLARE_ZONE_ID` and `vars.REPLICA_COUNT` — the same syntax as
repository variables, but GitHub supplies the correct per-environment value
automatically based on the job's `environment:` declaration.

### 6.2 Create the `SETTINGS_PAT`

The `SETTINGS_PAT` is a fine-grained Personal Access Token that the _Apply
settings_ workflow uses to manage repository settings, labels, rulesets, and
variables through the GitHub API.

1. Go to **GitHub.com** → click your avatar → **Settings** → **Developer
   settings** → **Personal access tokens** → **Fine-grained tokens** →
   **Generate new token**.
2. Fill in:
   - **Token name**: `SETTINGS_PAT`
   - **Expiration**: choose a date (maximum 1 year — set a calendar reminder)
   - **Resource owner**: your organization or account
   - **Repository access**: **Only select repositories** → select this
     repository
3. Under **Repository permissions**, set:
   - **Administration**: Read and write
   - **Contents**: Read-only
   - **Metadata**: Read-only (selected automatically)
4. Click **Generate token** and copy it immediately — it is shown only once.
5. Go to **Settings** → **Environments** → **repository-settings** → **Add
   secret**.
   - Name: `SETTINGS_PAT`
   - Value: the token you just copied
6. Click **Add secret**.

> [!NOTE] Fine-grained tokens expire. Add a calendar reminder to rotate this
> token before it lapses — an expired `SETTINGS_PAT` silently breaks the _Apply
> settings_ workflow on every push to `main`.

### 6.3 Set repository secrets

Go to **Settings** → **Secrets and variables** → **Actions** → **Secrets** tab →
**New repository secret** for each of the following:

| Secret name            | Value                           | Source                                |
| ---------------------- | ------------------------------- | ------------------------------------- |
| `AWS_ROLE_ARN`         | IAM role ARN for GitHub Actions | Phase 1.2 — `github_actions_role_arn` |
| `CLOUDFLARE_API_TOKEN` | Cloudflare API token            | Phase 3.2                             |

> [!NOTE]<br> Database passwords (master, admin, app) are **not** stored in
> GitHub. They are generated by the RDS Terraform module (`random_password`) on
> first apply and written directly to SSM Parameter Store. CI reads them from
> SSM at runtime — no password secrets are required in GitHub.

### 6.4 Set repository variables

Go to **Settings** → **Secrets and variables** → **Actions** → **Variables** tab
→ **New repository variable** for each of the following:

| Variable name     | Value                         | Source                                            |
| ----------------- | ----------------------------- | ------------------------------------------------- |
| `AWS_REGION`      | e.g. `eu-west-1`              | Phase 1.1                                         |
| `PROJECT_NAME`    | e.g. `my-api`                 | Phase 1.1 — same `project_name` used in Terraform |
| `ECR_REPOSITORY`  | same value as `PROJECT_NAME`  | The ECR repository name equals `project_name`     |
| `TF_STATE_BUCKET` | e.g. `my-api-terraform-state` | Phase 1.2 — `state_bucket_name` output            |
| `TF_LOCK_TABLE`   | e.g. `my-api-terraform-locks` | Phase 1.2 — `lock_table_name` output              |
| `DOMAIN`          | e.g. `domain.com`             | Your production apex domain                       |
| `DEV_DOMAIN`      | e.g. `devdomain.com`          | Your staging/dev apex domain                      |

## Phase 7 — Repository & first push

### 7.1 Configure CODEOWNERS

The `.github/CODEOWNERS` file defines who is automatically requested for review
on pull requests. Edit it to reflect your team before the first push.

Owners can be individual GitHub usernames (e.g. `@alice`) or organization team
slugs (e.g. `@acme/backend`). Teams must exist in your organization before
review requests will work.

> [!WARNING]<br> GitHub silently ignores CODEOWNERS entries that reference
> non-existent users or teams. The file will not produce review requests until
> every referenced owner exists.

#### Solo developer

The ruleset requires one approving review before merging to `main`. A PR author
cannot approve their own PR, which would block every merge. To allow yourself to
bypass this:

1. Find your numeric GitHub user ID — open this URL in a browser (no login
   required), replacing `YOUR_USERNAME` with your GitHub username:

   ```
   https://api.github.com/users/YOUR_USERNAME
   ```

   Copy the `id` field from the JSON response.

2. Open `.github/settings/rulesets.json` and add yourself to `bypass_actors`:

   ```json
   {
     "bypass_actors": [
       {
         "actor_id": 41898282,
         "actor_type": "Integration",
         "bypass_mode": "always"
       },
       {
         "actor_id": "YOUR_NUMERIC_ID",
         "actor_type": "RepositoryRole",
         "bypass_mode": "always"
       }
     ]
   }
   ```

### 7.2 Create the repository and push

Create a new **empty** repository on GitHub — no README, no .gitignore, no
license. Then:

```bash
git init
git add .
git commit -m "chore: initial commit"
git remote add origin git@github.com:<org>/<repo>.git
git push -u origin main
```

Tag the initial state so that semantic-release has a baseline for its first
version calculation:

```bash
git tag 0.0.0
git push origin 0.0.0
```

Use `0.0.0` rather than `1.0.0` so that the first real release version is
determined entirely by the commits themselves (`feat:` -> `0.1.0`, `feat!:` ->
`1.0.0`). After this, never create tags manually — semantic-release manages
them.

## Phase 8 — Verify

### 8.1 CI passes

Open **Actions** → **CI** in your repository and watch the workflow triggered by
the push. Two jobs run in sequence:

1. **quality** — PHP linting, static analysis, unit and functional tests. No
   credentials required.
2. **build-prod** — builds the production Docker image and pushes it to ECR.
   Requires `AWS_ROLE_ARN`, `AWS_REGION`, and `ECR_REPOSITORY`.

Both jobs must be green. If `build-prod` fails, check that the secrets and
variables from Phase 6 were entered correctly.

### 8.2 Settings applied

The _Apply settings_ workflow runs automatically on the first push because it
touches `.github/workflows/apply-settings.yml`. Go to **Actions** → **Apply
repository settings** and confirm it succeeded. Once it does:

- Branch protection on `main` is active
- Labels are created
- Repository rulesets are enforced

### 8.3 Staging deploys

The [deployment to staging](../.github/workflows/deploy-staging.yml) workflow
triggers automatically after **CI** succeeds on `main`. Go to **Actions** →
**Deploy Staging** and confirm it completes successfully. When done, your
staging API is live at `https://api.<DEV_DOMAIN>`.

If staging fails on the first run, check that the repository variables in Phase
6.4 — particularly `TF_STATE_BUCKET`, `TF_LOCK_TABLE`, and `DEV_DOMAIN` — are
set correctly, and that `CLOUDFLARE_ZONE_ID` is configured as a `staging`
environment variable (Phase 6.1.1).

## What to do next

- [ ] Fill in `docs/101-dev-setup.md` with onboarding steps for developers
      joining the project
- [ ] Share the definition of done with the team
- [ ] Production deploys on every tag pushed by semantic-release — verify the
      first production release by merging a `feat:` PR to `main`
