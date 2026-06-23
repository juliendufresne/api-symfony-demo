# ADR-009: FrankenPHP as PHP Runtime (Worker Mode)

**Status:** Accepted<br> **Deciders:** Tech Lead

## Context

The application needs a PHP runtime that:

- Handles HTTP natively without a separate reverse proxy in development
- Supports long-lived worker processes to avoid per-request bootstrap cost
- Integrates with the existing Caddy-based TLS and routing setup in production
- Does not require a separate PHP-FPM + nginx container pair

## Options Considered

### Option 1 — PHP-FPM + nginx

**Pros:**

- Battle-tested combination; widely documented
- Familiar to most PHP developers

**Cons:**

- Two processes to manage and coordinate (FPM pool + nginx config)
- FastCGI adds per-request process-spawning overhead unless a persistent pool is configured
- Env vars are re-read on each worker spawn — no in-process caching across requests

### Option 2 — FrankenPHP (worker mode)

**Pros:**

- Single binary embeds Caddy, PHP, and a worker-mode runtime
- Workers are long-lived PHP processes: bootstrap runs once, subsequent requests reuse the
  same process memory (APCu cache, compiled routes, Symfony container)
- Env vars are read at worker startup — consistent with ADR-004's decision to inject env
  vars at runtime rather than compile time
- No separate reverse-proxy container in development; Caddy handles TLS and routing natively
- Official `dunglas/frankenphp` Docker image provides the base (`ops/docker/app/Dockerfile:15`)

**Cons:**

- Worker-mode requires that application code is stateless across requests (no global mutable
  state); Symfony's kernel reset between requests handles this automatically
- Smaller community than PHP-FPM; fewer StackOverflow answers

### Option 3 — RoadRunner

**Pros:**

- Mature worker-mode PHP runtime; used in production by large PHP projects

**Cons:**

- Requires Go binary as a sidecar; adds a second language to the operations surface
- No embedded Caddy — still requires a separate reverse proxy

## Decision

**FrankenPHP in worker mode** as the sole PHP runtime. It replaces PHP-FPM and nginx for
both development and production. Caddy is embedded — the `Caddyfile.development` and
`Caddyfile.production` files configure routing and TLS without any additional container.

## Consequences

- Worker startup reads env vars once; APCu cache survives across requests within the same
  worker — consistent with ADR-004 and enables in-process caching patterns
- The Dockerfile has five stages targeting FrankenPHP:
  `base → vendor → build → dev / production`
  (`ops/docker/app/Dockerfile`)
- `apcu` PHP extension is installed in the `base` stage and is effective because workers
  are long-lived (`ops/docker/app/Dockerfile:22-23`)
- Development uses `Caddyfile.development` (file watching enabled); production uses
  `Caddyfile.production` (file watching disabled, OPcache optimised)
- Application code must not hold mutable global state across requests; Symfony's
  `framework.yaml` worker-mode configuration handles kernel reset automatically
