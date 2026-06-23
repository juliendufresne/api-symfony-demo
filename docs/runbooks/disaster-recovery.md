# Disaster Recovery

Covers the recovery procedures for three failure scenarios and defines
RTO/RPO targets.

## Recovery Objectives

| Metric | Target | Scenario                            |
| ------ | ------ | ----------------------------------- |
| RTO    | 5 min  | ECS task failure (auto-restart)     |
| RTO    | 20 min | Bad deploy (ECS rollback)           |
| RTO    | 60 min | Full DB restore from PITR           |
| RPO    | 5 min  | RDS PITR granularity (7-day window) |

---

## Scenario 1: ECS service down or crash-looping

**Symptom:** ALB health checks fail; `/health` returns 5xx or times out.

**Resolution:** Follow `docs/runbooks/deployment-rollback.md`.

ECS will auto-restart failed tasks within ~30 seconds. If the issue is a bad
deploy, the rollback runbook steps bring the service back within the 20-minute
RTO target.

---

## Scenario 2: Database corrupted or data lost

**Symptom:** Application errors referencing missing tables or rows; `GET /health`
returns `{"status":"degraded","checks":{"database":false}}`.

**Resolution:** Follow `docs/runbooks/backup-restore.md` in full.

Summary:

1. Restore RDS from PITR or named snapshot to a new `*-restore` instance.
2. Update SSM parameters `DATABASE_URL` and `ADMIN_DATABASE_URL` with the new endpoint.
3. Run bootstrap + migrations ECS tasks.
4. Force a new ECS deployment.
5. Smoke test the health endpoint.
6. Clean up the old instance once the restore is verified.

Target: complete within 60-minute RTO window.

---

## Scenario 3: Region-wide AWS failure

**Symptom:** All AWS resources in the primary region are unreachable.

**Resolution:**

1. **Provision a new environment in a second region** using the same Terraform
   modules. Update backend config keys with a region suffix to avoid state key
   collisions.

2. **Restore the database** using PITR against the most recent automated snapshot.
   Cross-region snapshot copies are not currently automated — see the deferred
   items in the plan. The RPO in a full-region failure is the age of the last
   snapshot before the failure (~24 hours maximum, typically much less).

3. **Push the same container image.** ECR repositories are region-scoped, but
   you can push the same image SHA to an ECR repository created in the new region.
   The image SHA is pinned in the ECS task definition — use the same git SHA tag.

4. **Update Cloudflare DNS.** Change the `api.<domain>` CNAME to point to the
   new region's ALB DNS name. With `ttl = 300`, DNS propagation completes within
   5 minutes globally.

5. **Smoke test** the new region's health endpoint.

> **Note:** Multi-region is a deliberate deferral (see ADR-003). Enable
> `aws_db_instance_automated_backups_replication` before any financial or
> compliance requirement mandates cross-region RPO.

---

## Annual DR Drill Checklist

| Step | Action                                                                     |
| ---- | -------------------------------------------------------------------------- |
| 1    | Confirm CloudWatch alarms are in OK state                                  |
| 2    | Confirm SNS email subscription is active (check inbox)                     |
| 3    | Perform the quarterly backup restore drill (see `backup-restore.md`)       |
| 4    | Test ECS rollback procedure against staging (see `deployment-rollback.md`) |
| 5    | Verify Cloudflare DNS TTL is 300 on all environment records                |
| 6    | Review and update RTO/RPO targets if infrastructure has changed            |
| 7    | Confirm ≥ 2 engineers have AWS console access and can perform each step    |
| 8    | Record drill date, participants, and any gaps found in the operational log |
