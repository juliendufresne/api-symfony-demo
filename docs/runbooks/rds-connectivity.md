# RDS Connectivity — On-demand dbconsole Task

There is no bastion host. Database access is provided through an ephemeral ECS
Fargate task (`dbconsole`) launched on demand and reached via ECS Exec. Sessions
are logged to CloudWatch. The task is stopped when work is complete — no
persistent infrastructure, no SSH keys.

**Always connect as `admin_<env>`** (via `ADMIN_DATABASE_URL`). Never use master
credentials for ad-hoc queries; master credentials are for bootstrap only.

## Symptom

One or more of the following:

- Application logs show `SQLSTATE[08006]`, `Connection refused`, or similar
  database connection errors
- The `/health` endpoint returns HTTP 500 with a database-related message
- Queries time out; ECS tasks are healthy but requests hang
- You need to inspect the live database schema or run a one-off query

## Resolution

### 1. Look up environment values from Terraform outputs

```bash
ENV=production  # or staging

CLUSTER=$(cd ops/infra/environments/$ENV && terraform output -raw ecs_cluster_name)
SUBNETS=$(cd ops/infra/environments/$ENV && terraform output -raw public_subnet_ids_csv)
MIGRATION_SG=$(cd ops/infra/environments/$ENV && terraform output -raw ecs_migration_sg_id)
PROJECT=$(cd ops/infra/environments/$ENV && terraform output -raw ecs_cluster_name | cut -d- -f1)
TASK_FAMILY="${PROJECT}-${ENV}-dbconsole"
```

### 2. Launch the ephemeral dbconsole task with ECS Exec enabled

```bash
TASK_ARN=$(aws ecs run-task \
  --cluster "$CLUSTER" \
  --task-definition "$TASK_FAMILY" \
  --launch-type FARGATE \
  --enable-execute-command \
  --network-configuration "awsvpcConfiguration={subnets=[$SUBNETS],securityGroups=[$MIGRATION_SG],assignPublicIp=ENABLED}" \
  --query 'tasks[0].taskArn' --output text)

echo "Task ARN: $TASK_ARN"
aws ecs wait tasks-running --cluster "$CLUSTER" --tasks "$TASK_ARN"
```

### 3. Shell into the task — the session is logged to CloudWatch

```bash
aws ecs execute-command \
  --cluster "$CLUSTER" \
  --task "$TASK_ARN" \
  --container dbconsole \
  --interactive \
  --command "/bin/sh"
```

Inside the container, `ADMIN_DATABASE_URL` is already injected:

```sh
# Connect to PostgreSQL
psql "$ADMIN_DATABASE_URL"
```

Common diagnostic queries once connected:

```sql
-- Verify connectivity and current database
SELECT current_database(), current_user, now();

-- Check active connections and locks
SELECT pid, usename, application_name, state, wait_event_type, wait_event
FROM pg_stat_activity
WHERE state != 'idle';

-- Check long-running queries
SELECT pid, now() - pg_stat_activity.query_start AS duration, query, state
FROM pg_stat_activity
WHERE (now() - pg_stat_activity.query_start) > interval '5 minutes';
```

### 4. Stop the task when done

```bash
aws ecs stop-task --cluster "$CLUSTER" --task "$TASK_ARN"
```

## Verifying the session audit trail

All ECS Exec sessions are logged to CloudWatch under
`/ecs/<project>/<env>/exec`. To confirm the session was captured:

```bash
aws logs filter-log-events \
  --log-group-name "/ecs/${PROJECT}/${ENV}/exec" \
  --start-time "$(date -d '10 minutes ago' +%s)000"
```

## Confirming pgaudit is active (after Phase 3 reboot)

```sql
SHOW shared_preload_libraries;
-- → should contain pgaudit

-- DDL statements will appear in CloudWatch under /aws/rds/instance/<project>-<env>/postgresql
```
