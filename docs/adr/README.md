# Architecture Decision Records

This folder contains Architecture Decision Records (ADRs) for this project. An
ADR documents a significant architectural or technical decision: the context
that drove it, the options that were considered, the decision taken, and the
consequences accepted.

ADRs are **immutable once accepted** — they are a historical record. If a
decision is reversed or superseded, the original ADR is marked `Superseded` and
a new ADR documents the replacement decision.

## Index

| ADR     | Title                                                                                      | Status   | Date            |
| ------- | ------------------------------------------------------------------------------------------ | -------- | --------------- |
| ADR-001 | [JSON field naming](001-json-field-naming.md)                                              | Accepted | Project Startup |
| ADR-002 | [Hexagonal architecture with pragmatic DDD](002-hexagonal-architecture.md)                 | Accepted | Project Startup |
| ADR-003 | [Production infrastructure (AWS ECS Fargate)](003-infrastructure.md)                       | Accepted | Project Startup |
| ADR-004 | [Runtime env injection — no `composer dump-env prod`](004-runtime-env-injection.md)        | Accepted | Project Startup |
| ADR-005 | [API versioning strategy (URL path versioning)](005-api-versioning.md)                     | Accepted | Project Startup |
| ADR-006 | [Authentication mechanism (JWT RS256)](006-authentication.md)                              | Accepted | Project Startup |
| ADR-007 | [Event sourcing for the User bounded context](007-event-sourcing.md)                       | Accepted | Project Startup |
| ADR-008 | [CI pull-request trigger conditions](008-ci-pull-request-trigger-conditions.md)            | Accepted | Project Startup |
| ADR-009 | [FrankenPHP as PHP runtime (worker mode)](009-frankenphp-runtime.md)                       | Accepted | Project Startup |
| ADR-010 | [PostgreSQL role separation and Row-Level Security](010-postgresql-role-separation-rls.md) | Accepted | Project Startup |
| ADR-011 | [HTTP error responses — RFC 9457 Problem Details](011-problem-details-errors.md)           | Accepted | Project Startup |
| ADR-012 | [Observability stack (structured logging, PII scrubbing, Sentry)](012-observability.md)    | Accepted | Project Startup |
| ADR-013 | [PostgreSQL (Doctrine DBAL) as cache backend](013-cache-backend.md)                        | Accepted | Project Startup |

## How to add a new ADR

1. **Pick the next number.** ADR numbers are zero-padded to three digits: `001`,
   `002`, `003`, ...
2. **Create the file** in this folder using the naming convention:
   `NNN-short-hyphenated-title.md`
3. **Copy the template** below and fill in each section.
4. **Add a row** to the Index table above.

### ADR template

```markdown
# ADR-NNN: Short Title

**Date:** YYYY-MM-DD **Status:** Proposed **Deciders:** Tech Lead

## Context

Describe the situation, constraints, and forces that make a decision necessary.
Explain _why_ a decision is needed, not _what_ the decision is.

## Options Considered

### Option 1 — Description

**Pros:**

- ...

**Cons:**

- ...

### Option 2 — Description

**Pros:**

- ...

**Cons:**

- ...

## Decision

State the decision in one or two sentences. Reference the chosen option by name.

## Consequences

List the consequences — positive, negative, and neutral — that follow from the
decision. Include accepted trade-offs and any future migration paths.
```

## Status vocabulary

| Status       | Meaning                                               |
| ------------ | ----------------------------------------------------- |
| `Proposed`   | Under discussion; not yet accepted by the team        |
| `Accepted`   | Decision taken and in effect                          |
| `Superseded` | Replaced by a later ADR (link to the replacement ADR) |
| `Deprecated` | No longer relevant; kept for historical reference     |
