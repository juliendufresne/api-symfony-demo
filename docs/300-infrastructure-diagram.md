# 300 — Infrastructure Architecture Diagram

Visual overview of the AWS infrastructure for this project. For Terraform module
structure and provisioning steps, see `301-infrastructure.md`.

## Architecture Overview

```mermaid
graph TB
    classDef internet  fill:#dbeafe,stroke:#3b82f6,color:#1e3a5f
    classDef public    fill:#dcfce7,stroke:#22c55e,color:#14532d
    classDef private   fill:#fee2e2,stroke:#ef4444,color:#7f1d1d
    classDef managed   fill:#fef9c3,stroke:#eab308,color:#713f12

    INET(["Internet"]):::internet
    CF["Cloudflare DNS\napi.domain → CNAME → ALB DNS"]:::internet

    subgraph AWS["AWS — eu-west-1"]
        ECR[("ECR\nDocker image registry")]:::managed
        SSM[/"SSM Parameter Store\nDATABASE_URL\nADMIN_DATABASE_URL\nMASTER_DATABASE_URL\nAPP_SECRET + DB passwords"/]:::managed
        CWL(["CloudWatch Logs\n/ecs/project/env · 14-day retention"]):::managed
        TF[("S3 + DynamoDB\nTerraform remote state\n+ lock table")]:::managed

        subgraph VPC["VPC · 10.0.0.0/16"]
            IGW(["Internet Gateway"])

            subgraph PUB["Public Subnets · 10.0.0.0/24 · 10.0.1.0/24 · AZ-a & AZ-b"]
                ALB["ALB  (shared across all environments)\n:80 — redirect → HTTPS :443\n:443 — host-based routing rules\n   api.domain         → production TG\n   staging.domain     → staging TG\n   pr-N.preview.domain → preview-N TG\n(default action: 404)"]:::public
                ECSSVC["ECS Fargate Service Tasks\napp · port 8080\nassign_public_ip = true\n(Fargate Spot for non-prod)"]:::public
                ECSJOB["ECS One-off Tasks\nmigrate · bootstrap · schema\nassign_public_ip = true\n(run-task, not service)"]:::public
            end

            subgraph PRIV["Private Subnets · 10.0.10.0/24 · 10.0.11.0/24 · AZ-a & AZ-b · no internet route"]
                RDS[("RDS PostgreSQL 18\ndb.t4g.micro · gp3 20 GB\npublicly_accessible = false\nmulti_az = false")]:::private
            end
        end
    end

    INET        -->|"HTTP :80 / HTTPS :443"| IGW
    IGW         -->                           ALB
    CF          -. "CNAME resolves\nto ALB DNS" .-> ALB
    ALB         -->|":8080"| ECSSVC
    ECSSVC      -->|"PostgreSQL :5432\n(ECS Task SG → RDS SG)"| RDS
    ECSJOB      -->|"PostgreSQL :5432\n(ECS Migration SG → RDS SG)"| RDS
    ECSSVC      -->|"image pull\n(outbound via public IP)"| ECR
    ECSJOB      -->|"image pull\n(outbound via public IP)"| ECR
    ECSSVC      -->|"fetch secrets at startup\n(outbound via public IP)"| SSM
    ECSJOB      -->|"fetch secrets at startup\n(outbound via public IP)"| SSM
    ECSSVC      -->|"stdout logs"| CWL
    ECSJOB      -->|"stdout logs"| CWL
```

> ECS tasks run in **public subnets with a public IP** — there is no NAT
> Gateway. Outbound traffic to ECR, SSM, and CloudWatch goes directly over the
> internet. RDS lives in a **private subnet with no internet route** —
> reachable only from within the VPC. Migration/bootstrap tasks use a separate
> security group (no ALB ingress required).
>
> ECS tasks distribute across 2 AZs (public subnets, handled by ECS scheduler).
> RDS `multi_az = false` — deliberate cost trade-off (ADR-003). Enable RDS
> `multi_az = true` before any financial or compliance requirement.

---

## Security Groups

| Security group     | Inbound                                                       | Outbound                                      |
| ------------------ | ------------------------------------------------------------- | --------------------------------------------- |
| `alb-sg`           | `:80` from `0.0.0.0/0`<br>`:443` from `0.0.0.0/0`             | `:8080` → `ecs-task-sg`                       |
| `ecs-task-sg`      | `:8080` from `alb-sg`                                         | All (`0.0.0.0/0`) — ECR, SSM, RDS, CloudWatch |
| `ecs-migration-sg` | _(none)_                                                      | All (`0.0.0.0/0`) — ECR, SSM, RDS             |
| `rds-sg`           | `:5432` from `ecs-task-sg`<br>`:5432` from `ecs-migration-sg` | _(stateful — responses allowed)_              |

---

## ECS Task Types

| Task            | Security group     | Triggered by                                  | Purpose                                       |
| --------------- | ------------------ | --------------------------------------------- | --------------------------------------------- |
| `app` (service) | `ecs-task-sg`      | ECS Service (rolling deploy)                  | Serves HTTP traffic on `:8080`                |
| `migrate`       | `ecs-migration-sg` | Deploy workflow (run-task)                    | `doctrine:migrations:migrate` — admin DB user |
| `bootstrap`     | `ecs-migration-sg` | Deploy workflow (run-task, first deploy only) | Creates DB roles and schema via master user   |
| `schema`        | `ecs-migration-sg` | Preview deploy/destroy workflows              | Creates / drops `preview_N` schema            |

---

## IAM Credential Tiers

```
ECS Service Task Execution Role    ──reads──▶  DATABASE_URL, APP_SECRET
ECS Migration Task Execution Role  ──reads──▶  ADMIN_DATABASE_URL
ECS Bootstrap Task Execution Role  ──reads──▶  MASTER_DATABASE_URL, ADMIN_DB_PASSWORD, APP_DB_PASSWORD
```

Each role can only read the SSM parameters it strictly needs. The master
password is never stored in CI — it is set once during the initial local
`terraform apply`.

---

## Multi-environment Topology

```
infra/main/        ── one VPC, one ALB, one ECR repository (shared by all environments)
infra/environments/
  production/      ── ECS cluster + RDS + SSM params + ALB rule + Cloudflare record
  staging/         ── ECS cluster + RDS + SSM params + ALB rule + Cloudflare record
  preview-shared/  ── one shared RDS for all PRs (preview_N schemas)
  preview/         ── per-PR ECS cluster + SSM params + ALB rule + Cloudflare record
```

Preview environments share a single RDS instance (`preview-shared`). Each PR
gets its own PostgreSQL schema (`preview_N`) on that shared instance, isolated
from other PRs and from staging/production.
