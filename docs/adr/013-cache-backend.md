# ADR-013: PostgreSQL (Doctrine DBAL) as Cache Backend

**Status:** Accepted<br> **Deciders:** Tech Lead

## Context

The application needs a production cache backend to back `cache.app` and the
`cache.rate_limiter` pool used by the login and registration endpoints. A backend must
satisfy three requirements:

1. **Shared state** — multiple application replicas must see the same cache (critical for
   the rate limiter to be meaningful).
2. **Durable across restarts** — a process replacement or rolling deploy must not reset
   rate-limiter counters.
3. **Minimal operational cost** — a solo project with low traffic cannot justify a
   dedicated caching service.

## Options Considered

### Option 1 — AWS ElastiCache Redis

The originally intended solution. `cache.t4g.micro` costs ~$12/month on top of the
existing $46/month infrastructure. Satisfies all requirements but adds a service to
manage and pay for.

### Option 2 — APCu (FrankenPHP worker memory)

Zero cost. APCu survives across requests within a long-lived FrankenPHP worker (see
ADR-009). However, APCu is per-process and per-task: each ECS task has an independent
in-memory store, so the rate-limiter counters are not shared across replicas. State is
also lost on every task replacement or deploy.

### Option 3 — Doctrine DBAL adapter on existing RDS PostgreSQL ✓ Selected

`cache.adapter.doctrine_dbal` uses the Doctrine DBAL connection already configured for
the application (`doctrine.dbal.default_connection`). The adapter reads and writes a
`cache_items` table (created by migration `Version20260511000000`).

**Monthly cost added:** $0 — the `RDS db.t4g.micro` instance is already provisioned.

**Pros:**

- Shared across all ECS task replicas — rate limiter behaves correctly under any
  replica count.
- Persists across task restarts, rolling deploys, and Fargate Spot interruptions.
- No new service, no new credentials, no new monitoring surface.
- The `cache_items` table is created and privilege-scoped by a standard Doctrine
  migration — consistent with ADR-010's role-separation model.

**Cons:**

- Cache reads and writes incur a network round-trip to RDS (vs. in-process APCu).
  Negligible at current traffic levels; relevant only if cache hit rate becomes a
  bottleneck.
- PostgreSQL is not optimised as a cache store; at very high request rates Redis would
  outperform it.

## Decision

Use `cache.adapter.doctrine_dbal` backed by `doctrine.dbal.default_connection` for
both `cache.app` and `cache.rate_limiter`.

## Consequences

- Migration `Version20260511000000` must run before the first deployment that carries
  this change; the adapter will attempt auto-creation on first miss if the table is
  absent, which will fail because the app DB role lacks `CREATE TABLE`.
- The `REDIS_URL` SSM parameter (previously injected into production and staging ECS
  tasks) can be decommissioned once the deployment is confirmed healthy.
- **Evolution path:** if traffic grows to a level where PostgreSQL cache latency becomes
  measurable, AWS ElastiCache Redis (`cache.t4g.micro`, ~$12/month) is a drop-in
  replacement — swap `cache.adapter.doctrine_dbal` for `cache.adapter.redis` and add
  the ElastiCache cluster to the Terraform configuration. No application logic changes
  are required.
