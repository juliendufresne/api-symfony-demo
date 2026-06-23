# Manually Running Bootstrap or Migrations

## Symptom

One of the following:

- The database is out of sync after a partial failure and automatic re-deploy is
  not imminent
- The RDS instance was recreated and roles need to be re-bootstrapped

## Cause

The ECS run-task step failed or was interrupted, or the RDS instance was
replaced. Bootstrap is no longer part of the CI deploy sequence — it is a manual
operation.

## Resolution

**Prerequisites:** AWS credentials with `ecs:RunTask`, `ecs:DescribeTasks`,
`ecs:ListTasks`, and `ssm:GetParameter` permissions for the target environment.
Read the Terraform outputs for the environment you are targeting:

```bash
cd infra/environments/<env>  # staging | production
terraform output
```

Note: `ecs_cluster_name`, `bootstrap_task_definition_arn`,
`migrate_task_definition_arn`, `public_subnet_ids_csv`, `ecs_migration_sg_id`.

**Running the bootstrap task manually (staging or production):**

```bash
SQL_B64=$(base64 -w0 ops/infra/scripts/db-bootstrap.sql)
BOOTSTRAP_CMD='echo "$SQL_B64" | base64 -d | psql "$MASTER_DATABASE_URL" -v ON_ERROR_STOP=1 -v admin_user="$ADMIN_DB_USERNAME" -v admin_password="$ADMIN_DB_PASSWORD" -v app_user="$APP_DB_USERNAME" -v app_password="$APP_DB_PASSWORD" -v schema_name="$DB_SCHEMA" -v grant_create_db="$GRANT_CREATE_DB"'

OVERRIDES=$(jq -n \
  --arg sql_b64 "$SQL_B64" \
  --arg cmd "$BOOTSTRAP_CMD" \
  '{containerOverrides:[{name:"bootstrap",command:["/bin/sh","-c",$cmd],environment:[{name:"SQL_B64",value:$sql_b64},{name:"DB_SCHEMA",value:"public"},{name:"GRANT_CREATE_DB",value:"off"}]}]}')

TASK_ARN=$(aws ecs run-task \
  --cluster "<cluster_name>" \
  --task-definition "<bootstrap_task_def_arn>" \
  --launch-type FARGATE \
  --network-configuration "awsvpcConfiguration={subnets=[<subnet_ids_csv>],securityGroups=[<migration_sg_id>],assignPublicIp=ENABLED}" \
  --overrides "$OVERRIDES" \
  --query 'tasks[0].taskArn' \
  --output text)

aws ecs wait tasks-stopped --cluster "<cluster_name>" --tasks "$TASK_ARN"

aws ecs describe-tasks \
  --cluster "<cluster_name>" \
  --tasks "$TASK_ARN" \
  --query 'tasks[0].containers[0].exitCode' \
  --output text
```

**Running the migrate task manually (staging or production):**

```bash
TASK_ARN=$(aws ecs run-task \
  --cluster "<cluster_name>" \
  --task-definition "<migrate_task_def_arn>" \
  --launch-type FARGATE \
  --network-configuration "awsvpcConfiguration={subnets=[<subnet_ids_csv>],securityGroups=[<migration_sg_id>],assignPublicIp=ENABLED}" \
  --query 'tasks[0].taskArn' \
  --output text)

aws ecs wait tasks-stopped --cluster "<cluster_name>" --tasks "$TASK_ARN"

aws ecs describe-tasks \
  --cluster "<cluster_name>" \
  --tasks "$TASK_ARN" \
  --query 'tasks[0].containers[0].exitCode' \
  --output text
```

Replace bracketed placeholders with values from `terraform output`.
