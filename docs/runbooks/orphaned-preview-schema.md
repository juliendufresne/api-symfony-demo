# Orphaned Preview Schema After Destroy Failure

## Symptom

The `destroy-preview.yml` workflow failed at the **Drop schema** step (the
bootstrap task exited non-zero or timed out), but `terraform destroy` still ran
and removed the ECS cluster. The schema `preview_N` remains on the shared
preview RDS with no associated ECS environment.

## Cause

The bootstrap container failed to connect to RDS or the `psql` command exited
non-zero. This is logged as a warning and the destroy workflow proceeds to
`terraform destroy`, which removes the ECS infrastructure but leaves the
orphaned schema behind.

## Resolution

Use the schema task from any active preview environment (admin credentials — no
master required), or fall back to the bastion if no active PRs exist.

**Option A: Re-run via an active preview PR's schema task.**

```bash
cd infra/environments/preview
terraform init \
  -backend-config="bucket=<TF_STATE_BUCKET>" \
  -backend-config="key=preview/pr-<active_pr>/terraform.tfstate" \
  -backend-config="dynamodb_table=<TF_LOCK_TABLE>" \
  -backend-config="region=<aws_region>"

CLUSTER=$(terraform output -raw ecs_cluster_name)
SCHEMA_TASK_DEF=$(terraform output -raw schema_task_definition_arn)
SUBNETS=$(terraform output -raw public_subnet_ids_csv)
MIGRATION_SG=$(terraform output -raw ecs_migration_sg_id)
```

Then drop the orphaned schema:

```bash
PR_SCHEMA="preview_<N>"  # the orphaned PR number
SQL_B64=$(base64 -w0 ops/infra/scripts/db-drop-schema.sql)
DROP_CMD='echo "$SQL_B64" | base64 -d | psql "$ADMIN_DATABASE_URL" -v ON_ERROR_STOP=1 -v schema_name="$DB_SCHEMA"'

OVERRIDES=$(jq -n \
  --arg sql_b64 "$SQL_B64" \
  --arg cmd "$DROP_CMD" \
  --arg schema "$PR_SCHEMA" \
  '{containerOverrides:[{name:"schema",command:["/bin/sh","-c",$cmd],environment:[{name:"SQL_B64",value:$sql_b64},{name:"DB_SCHEMA",value:$schema}]}]}')

TASK_ARN=$(aws ecs run-task \
  --cluster "$CLUSTER" \
  --task-definition "$SCHEMA_TASK_DEF" \
  --launch-type FARGATE \
  --network-configuration "awsvpcConfiguration={subnets=[$SUBNETS],securityGroups=[$MIGRATION_SG],assignPublicIp=ENABLED}" \
  --overrides "$OVERRIDES" \
  --query 'tasks[0].taskArn' \
  --output text)

aws ecs wait tasks-stopped --cluster "$CLUSTER" --tasks "$TASK_ARN"
```

**Option B: Via the bastion (if no active preview PRs exist).**

Follow the [RDS connectivity runbook](rds-connectivity.md) to open a tunnel to
the shared preview RDS, then:

```sql
DROP SCHEMA IF EXISTS "preview_<N>" CASCADE;
```

**Verify the schema is gone:**

```sql
SELECT schema_name FROM information_schema.schemata WHERE schema_name LIKE 'preview_%';
```
