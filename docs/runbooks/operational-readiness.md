# Operational Readiness

Covers on-call responsibilities, incident response, maintenance windows,
SLAs/SLOs, and access governance.

---

## On-call rotation

- **Who is on-call**: Define a rotation of at least two engineers before the
  first public launch. Document names and contact details in the team's internal
  wiki or PagerDuty configuration.
- **Notification channels**: PagerDuty (or equivalent) → SMS + push. Escalation
  path: primary engineer → secondary engineer → engineering manager.
- **Handoff cadence**: Weekly rotation, handed off Monday 09:00 local time.
- **On-call expectations**: Acknowledge critical alerts within 15 minutes;
  respond with a status update within 30 minutes.

> **Not yet configured.** Complete before the first production launch.

---

## Incident response playbook

### Severity classification

| Severity | Definition                                     | Response time     |
| -------- | ---------------------------------------------- | ----------------- |
| P1       | Production fully down or data loss in progress | 15 min            |
| P2       | Major feature broken or >10% error rate        | 1 hour            |
| P3       | Minor degradation, workaround exists           | Next business day |

### P1/P2 response steps

1. **Detect**: alert fires in PagerDuty or CloudWatch. On-call engineer is
   paged.
2. **Acknowledge**: assign the incident in PagerDuty within 15 min (P1) or 1
   hour (P2).
3. **Diagnose**: check CloudWatch logs, Sentry (once integrated), and the health
   endpoint (`GET /health`).
4. **Mitigate**: roll back to the previous ECS task definition if the cause is a
   bad deploy (`docs/runbooks/deployment-rollback.md`). Otherwise apply a
   targeted fix.
5. **Communicate**: post a status update in the designated incident Slack
   channel every 30 minutes until resolved.
6. **Resolve**: confirm `/health` returns 200, error rate returns to baseline.
7. **Post-mortem**: within 48 hours of a P1, write a blameless post-mortem
   documenting root cause, timeline, and action items.

### Security breach

If a breach is suspected (unauthorised data access, leaked credentials):

1. Rotate `APP_SECRET` immediately (`docs/runbooks/app-secret-rotation.md`).
2. Rotate JWT keys (`make jwt-keys --overwrite`) and redeploy.
3. Rotate database credentials (`docs/runbooks/database-grants.md`).
4. Notify the data protection officer (DPO) within 24 hours.
5. GDPR Article 33: notify the supervisory authority within 72 hours if personal
   data was affected.

---

## Maintenance window policy

- **Scheduled windows**: Tuesdays 02:00–04:00 UTC. Used for large migrations,
  infrastructure changes, or certificate rotations.
- **Zero-downtime deploys**: standard deploys (rolling ECS update) require no
  maintenance window. See `docs/runbooks/deployment-rollback.md`.
- **Emergency patches**: can be deployed at any time; notify stakeholders before
  and after.
- **Database migrations**: must be backward-compatible for rolling deploys.
  Breaking schema changes require a maintenance window and coordination with all
  API consumers.

---

## Recovery Objectives

| Metric | Target | Scenario                            |
| ------ | ------ | ----------------------------------- |
| RTO    | 5 min  | ECS task failure (auto-restart)     |
| RTO    | 20 min | Bad deploy (ECS rollback)           |
| RTO    | 60 min | Full DB restore from PITR           |
| RPO    | 5 min  | RDS PITR granularity (7-day window) |

See `docs/runbooks/disaster-recovery.md` for detailed recovery procedures and
`docs/runbooks/backup-restore.md` for the quarterly restore drill checklist.

---

## SLAs / SLOs

| Metric        | Target                   | Measurement                        |
| ------------- | ------------------------ | ---------------------------------- |
| Availability  | 99.9% monthly uptime     | ALB + external uptime monitor      |
| Latency (p99) | < 500 ms                 | CloudWatch ALB TargetResponseTime  |
| Error rate    | < 0.1% of requests (5xx) | CloudWatch ALB HTTPCode_Target_5XX |
| Deployment    | ≤ 5 min to healthy       | ECS rolling update duration        |

SLOs are aspirational until monitoring and alerting are configured (Session E).

---

## Eliminating single-person dependencies

Every critical operation must be executable by at least two people:

| Operation           | Required access                               |
| ------------------- | --------------------------------------------- |
| Production deploy   | AWS console / CI pipeline (GitHub Actions)    |
| Database access     | AWS RDS IAM auth or master credentials in SSM |
| Secret rotation     | AWS SSM Parameter Store write access          |
| JWT key rotation    | `make jwt-keys` + SSM write access            |
| Incident escalation | PagerDuty escalation policy                   |

- AWS IAM: production access must be granted to ≥ 2 engineers.
- CI/CD secrets: stored in GitHub Actions secrets, manageable by repo admins (≥
  2 people with admin role).
- Do not store production credentials in a single person's password manager
  only.
