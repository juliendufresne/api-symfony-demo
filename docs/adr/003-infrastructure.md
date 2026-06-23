# ADR-003: Production Infrastructure

**Status:** Accepted<br> **Deciders:** Tech Lead

## Context

The starter requires a default production infrastructure supporting three
environments (preview, staging, production) with the following constraints:

- **Cost-sensitive:** default configuration targets low-baseline traffic; cost
  matters
- **Secure by default:** database not internet-accessible; SSH access through a
  single entry point
- **Scalable:** horizontal scaling without architectural changes when traffic
  grows
- **Three environments:**
  - `api.yourdomain.com` — production
  - `api.yourdevdomain.com` — staging (permanent)
  - `pr-{number}-api.yourdevdomain.com` — preview (ephemeral, per pull request)
- **DNS:** Cloudflare manages both domains; wildcard certificate covers
  `*.yourdevdomain.com`
- **Cloud-agnostic Terraform:** switching providers touches only
  provider-specific files

## Options Considered

### Option 1 — Hetzner VPS + Docker + Traefik

**Architecture:** One CX22 VPS per environment, Docker Compose, Traefik reverse
proxy, Hetzner private network for DB isolation, bastion CX11 VPS.

**Monthly cost:** ~€26/month (3 envs + managed PostgreSQL + bastion)

**Pros:**

- Cheapest option evaluated
- Traefik mental model identical to local dev environment
- Hetzner private network isolates the database at the network level at no extra
  cost
- Wildcard preview subdomains via Traefik host rules — no per-PR infrastructure
  provisioning complexity
- Very popular in the French PHP community; high familiarity

**Cons:**

- No native horizontal scaling — scaling requires VPS resize or manual load
  balancer addition
- Docker management on VPS is manual (image pulls, restarts, rollbacks)
- Not cloud-native; attracts less tooling investment than AWS/GCP
- Preview environments share a VPS with staging — noisy-neighbour risk
- K8s upgrade path requires a full re-architecture

### Option 2 — Hetzner K3s (lightweight Kubernetes)

**Architecture:** One CX32 running K3s, namespaces per environment, Hetzner
managed PostgreSQL on private network, bastion VPS.

**Monthly cost:** ~€23/month

**Pros:**

- Real Kubernetes — all K8s tooling and patterns apply
- Cheapest path to Kubernetes; scales by adding worker nodes
- Namespace isolation between environments

**Cons:**

- Self-managed K8s: K3s upgrades, etcd backups, node failure recovery are on the
  team
- Hetzner has no managed K8s control plane — not "managed Kubernetes"
- Smaller Terraform provider surface vs. AWS
- Less recognisable to teams outside the European PHP community

### Option 3 — OVH Managed Kubernetes

**Architecture:** OVH Managed K8s (free control plane), B2-7 worker nodes, OVH
managed PostgreSQL.

**Monthly cost:** ~€41/month

**Pros:**

- Truly managed Kubernetes control plane, free
- French company — GDPR and data sovereignty alignment
- Good Terraform provider

**Cons:**

- Worker node cost accumulates quickly; exceeds budget at full 3-env setup
- OVH tooling and community smaller than AWS
- NAT Gateway equivalent adds cost for private subnets

### Option 4 — Scaleway Kapsule

**Architecture:** Scaleway managed Kubernetes, DEV1-S worker nodes, Scaleway
managed PostgreSQL.

**Monthly cost:** ~€30–40/month

**Pros:**

- French company
- Control plane fee modest (~€7/month)
- Good developer experience

**Cons:**

- Control plane fee on top of worker nodes
- Preview environment lifecycle management (ephemeral namespaces per PR) adds
  GitHub Actions complexity
- Smaller community and Terraform provider than AWS

### Option 5 — AWS ECS Fargate + Private Subnets + NAT Gateway

**Architecture:** VPC with private subnets for ECS tasks and RDS, public subnets
for ALB only, NAT Gateway for outbound internet from private subnets, bastion
EC2 or SSM.

**Monthly cost:** ~$78/month

**Pros:**

- Textbook AWS security posture — ECS tasks have no public IPs
- Full managed services: ECS, RDS, ALB, ECR

**Cons:**

- NAT Gateway costs ~$32/month fixed, regardless of traffic — unacceptable for
  low-baseline projects
- Total cost nearly double the selected option
- Documented as the migration target when compliance or policy requires it (see
  `304-infrastructure-migration.md`)

### Option 6 — AWS ECS Fargate + Public Subnets + Security Groups ✓ Selected

**Architecture:** VPC with public subnets for ALB and ECS Fargate tasks, private
subnet for RDS only, security groups enforce all access control, bastion EC2
t4g.nano, Cloudflare DNS, ACM wildcard certificate.

**Monthly cost:** ~$46/month

**Cost breakdown:**

| Component                                                 | Cost/month |
| --------------------------------------------------------- | ---------- |
| ALB (1 shared, host-based routing across 3 envs)          | ~$16       |
| ECS Fargate — production (0.25 vCPU, 0.5 GB, on-demand)   | ~$9        |
| ECS Fargate — staging (0.25 vCPU, 0.5 GB, Fargate Spot)   | ~$3        |
| ECS Fargate — preview (Fargate Spot, ~25% uptime average) | ~$1        |
| RDS PostgreSQL db.t4g.micro (private subnet)              | ~$13       |
| Bastion EC2 t4g.nano                                      | ~$2        |
| ECR + misc (data transfer, CloudWatch Logs)               | ~$2        |
| **Total**                                                 | **~$46**   |

**Pros:**

- No NAT Gateway — ECS tasks use public IPs but security groups block all direct
  inbound access; only the ALB security group can reach the app containers
- RDS is in a private subnet with no internet route — only the ECS task security
  group can connect
- AWS Free Tier covers RDS db.t2.micro for 12 months (reduces year-1 cost to
  ~$33/month)
- Native ECS auto-scaling: increase task count, ALB distributes automatically —
  zero Terraform changes
- Fargate Spot on non-production cuts staging/preview compute by ~70%
- Preview environments ephemeral: ECS service + ALB listener rule + Cloudflare
  DNS record created on PR open, destroyed on PR close
- Clear migration path to private subnets + NAT Gateway when compliance or
  policy requires it (see `304-infrastructure-migration.md`)

**Cons:**

- ECS Fargate tasks in public subnets receive public IPs (though no inbound is
  permitted via security group)
- ALB is a fixed $16/month regardless of traffic
- More expensive than Hetzner-based options by ~$20/month

## Decision

**AWS ECS Fargate + public subnets + security groups** is the selected default.

The security model is sound: the database is network-isolated in a private
subnet; the application is reachable only through the ALB via security group
enforcement; SSH access is channelled through a single bastion host. Fargate
tasks having public IPs is a well-established AWS pattern and is not a security
gap given the security group posture.

The $46/month cost is higher than Hetzner but buys fully managed compute,
horizontal scaling without architecture changes, and a standard AWS toolchain
familiar to a wide audience — including French teams growing toward enterprise
scale.

## Network Topology

```
Internet (HTTPS 443 only)
        │
        ▼
┌───────────────────────────────────────────────┐
│  Public Subnets (multi-AZ)                    │
│  ┌─────────────────────────────────────────┐  │
│  │  ALB                                    │  │
│  │  - Listener: 443 (ACM wildcard cert)    │  │
│  │  - Host rules:                          │  │
│  │    api.domain.com      -> production TG │  │
│  │    api.devdomain.com   -> staging TG    │  │
│  │    *-api.devdomain.com -> preview TG    │  │
│  └─────────────────────────────────────────┘  │
│  ┌──────────────┐  ┌──────────────────────┐   │
│  │  Bastion     │  │  ECS Fargate Tasks   │   │
│  │  EC2 t4g.nano│  │  (public IP, no      │   │
│  │  SSH from    │  │   inbound except ALB │   │
│  │  known IPs   │  │   security group)    │   │
│  └──────┬───────┘  └──────────┬───────────┘   │
└─────────┼─────────────────────┼───────────────┘
          │ SSH tunnel          │ 5432
          ▼                     ▼
┌───────────────────────────────────────────────┐
│  Private Subnet                               │
│  ┌─────────────────────────────────────────┐  │
│  │  RDS PostgreSQL db.t4g.micro            │  │
│  │  No internet route                      │  │
│  │  Inbound: ECS task SG + bastion SG only │  │
│  └─────────────────────────────────────────┘  │
└───────────────────────────────────────────────┘
```

## Preview Environment Lifecycle

```
PR opened
    │
    ├── GitHub Actions deploys ECS service (Fargate Spot)
    ├── Creates ALB listener rule: pr-{n}-api.devdomain.com -> ECS service
    └── Creates Cloudflare DNS record: pr-{n}-api.devdomain.com -> ALB

PR closed
    │
    ├── Deletes ECS service
    ├── Deletes ALB listener rule
    └── Deletes Cloudflare DNS record
```

ACM wildcard certificate (`*.devdomain.com`) is provisioned once via Terraform
with Cloudflare DNS validation. The `pr-{n}-api.devdomain.com` pattern matches
the wildcard — no per-PR certificate is needed.

## Consequences

- **Accepted:** ECS tasks have public IPs — mitigated by security group
  enforcement. This is the NAT Gateway cost trade-off.
- **Accepted:** $46/month is higher than Hetzner alternatives — justified by
  managed services and scaling story.
- **Future:** migration to private subnets + NAT Gateway is documented and
  Terraform-ready when the project's security posture or compliance requirements
  demand it. See `304-infrastructure-migration.md`.
- **Future:** if traffic grows beyond a single db.t4g.micro, the upgrade path is
  vertical resize then read replica — both are single Terraform variable
  changes.
