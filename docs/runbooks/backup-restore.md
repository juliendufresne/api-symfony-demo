# Backup Restore

## Symptom

Data loss or corruption in the production database; need to restore to a known-good
state from an automated snapshot or a specific point in time.

## Cause

Accidental data deletion, failed migration with data loss, or storage corruption.

## Backup Policy

| Type                | Retention  | Notes                                                        |
| ------------------- | ---------- | ------------------------------------------------------------ |
| Automated snapshots | 7 daily    | RDS `backup_retention_period = 7`                            |
| PITR window         | 7 days     | ~5-minute granularity within the retention window            |
| Final snapshot      | Indefinite | Created on instance deletion (`skip_final_snapshot = false`) |

`deletion_protection = true` is set on the production RDS instance to prevent
accidental deletion via the AWS console or Terraform.

## Resolution

### 1. List available snapshots

```bash
aws rds describe-db-snapshots \
  --db-instance-identifier <project_name>-production \
  --query 'DBSnapshots[*].[DBSnapshotIdentifier,SnapshotCreateTime,Status]' \
  --output table
```

### 2a. Restore to a point in time (PITR)

```bash
aws rds restore-db-instance-to-point-in-time \
  --source-db-instance-identifier <project_name>-production \
  --target-db-instance-identifier <project_name>-production-restore \
  --restore-time 2026-05-01T12:00:00Z \
  --db-instance-class db.t4g.micro \
  --no-publicly-accessible
```

### 2b. Restore from a named snapshot

```bash
aws rds restore-db-instance-from-db-snapshot \
  --db-instance-identifier <project_name>-production-restore \
  --db-snapshot-identifier <snapshot-identifier> \
  --db-instance-class db.t4g.micro \
  --no-publicly-accessible
```

### 3. Wait for restore to complete

```bash
aws rds wait db-instance-available \
  --db-instance-identifier <project_name>-production-restore
```

### 4. Get new instance endpoint

```bash
aws rds describe-db-instances \
  --db-instance-identifier <project_name>-production-restore \
  --query 'DBInstances[0].Endpoint.Address' \
  --output text
```

### 5. Update SSM parameters to point to new instance

Update both `DATABASE_URL` and `ADMIN_DATABASE_URL` SSM SecureString parameters,
replacing the old hostname with the new restored instance endpoint. Use the exact
same parameter names and paths — ECS tasks read these at startup.

```bash
# Example: update DATABASE_URL (substitute real values)
aws ssm put-parameter \
  --name "/<project_name>/production/DATABASE_URL" \
  --value "postgresql://app_production:<password>@<new-endpoint>:5432/app?serverVersion=18&charset=utf8" \
  --type SecureString \
  --overwrite
```

Repeat for `ADMIN_DATABASE_URL` and `MASTER_DATABASE_URL` if needed.

### 6. Run bootstrap and migrations against restored instance

Follow `docs/runbooks/bootstrap-and-migrations.md` steps 3–4 to run the bootstrap
and migration ECS tasks against the new endpoint.

### 7. Force a new ECS deployment to pick up the new endpoint

```bash
aws ecs update-service \
  --cluster <project_name>-production \
  --service <project_name>-production \
  --force-new-deployment
```

### 8. Smoke test

```bash
curl -sf https://api.<domain>/health
```

Confirm `{"status":"ok","checks":{"database":true}}`.

### 9. Clean up (once verified)

After verifying the restored instance is working correctly, either:

- Delete the old broken instance (remove `deletion_protection` first if needed), or
- Delete the temporary restore instance if it was used for data inspection only.

```bash
# Remove deletion protection first
aws rds modify-db-instance \
  --db-instance-identifier <project_name>-production-restore \
  --no-deletion-protection \
  --apply-immediately

aws rds delete-db-instance \
  --db-instance-identifier <project_name>-production-restore \
  --skip-final-snapshot
```

---

## Quarterly Restore Drill Checklist

Schedule a restore drill every quarter to verify backups are recoverable.

| Step | Action                                                           |
| ---- | ---------------------------------------------------------------- |
| 1    | List current snapshots and confirm at least 7 exist              |
| 2    | Restore most recent snapshot to a `*-drill` instance             |
| 3    | Connect to `*-drill` instance and verify schema: `\dt app.*`     |
| 4    | Verify row counts match expected values for key tables           |
| 5    | Confirm `doctrine:migrations:status` shows no pending migrations |
| 6    | Delete the `*-drill` instance (`--skip-final-snapshot`)          |
| 7    | Record the drill date and outcome in the team's operational log  |

Target: drill completes within 60 minutes (full RTO for DB restore scenario).
