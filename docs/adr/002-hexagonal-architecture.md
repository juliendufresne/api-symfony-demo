# ADR-002: Application Architecture — Hexagonal with Pragmatic DDD

**Status:** Accepted<br> **Deciders:** Tech Lead

## Context

The PHP application requires an architecture pattern that separates business
logic from delivery mechanisms (HTTP) and persistence (Doctrine ORM). The choice
affects the directory structure, dependency rules, the long-term maintainability
of the codebase, and how new team members onboard to adding features.

Constraints:

- The starter ships a `HealthCheck` bounded context as a working example; the
  chosen architecture must produce a usable, runnable reference implementation
  in that context
- PHPStan runs at max level — the architecture must be expressible in a way that
  static analysis can verify boundary enforcement
- The team may grow; the architecture must not require full rewrites when domain
  complexity increases

## Options Considered

### Option 1 — Flat service layer

**Architecture:** Controllers call Service classes directly. Doctrine entities
mix persistence mapping with business logic. No domain layer. One `src/Service/`
directory for all business logic.

**Pros:**

- Familiar to any Symfony developer who has followed official tutorials
- Fastest initial scaffolding; minimal boilerplate for simple CRUD

**Cons:**

- No mechanical enforcement of boundaries — business logic bleeds into
  controllers or services become god classes as complexity grows
- Requires a full rewrite (not a refactor) to introduce proper domain boundaries
  later
- Doctrine entities expose persistence details (`#[ORM\Column]`) as part of the
  business model — no separation possible without a structural change
- Difficult to unit-test business logic without the full HTTP or Doctrine stack

### Option 2 — Full hexagonal (ports & adapters)

**Architecture:** Each bounded context (`HealthCheck/`, `User/`, etc.) contains
four sub-layers: `Domain/`, `Application/`, `Infrastructure/`, `Presentation/`.
Commands and Queries are plain PHP `readonly` classes handled by
`MessageHandlerInterface` handlers via Symfony Messenger (two buses: one for
commands, one for queries). Dependency rule enforced mechanically: outer layers
depend inward only; inner layers (`Domain/`, `Application/`) must not import
Symfony, Doctrine, or HTTP components.

**Pros:**

- PHPStan + `phpstan/phpstan-symfony` catch framework imports in domain classes
  at CI time — boundary enforcement is automated
- Symfony Messenger is a core Symfony package; CQRS adds no new dependency
- Business logic (Handlers) is testable with pure unit tests — no HTTP, no
  database required
- `HealthCheck/` ships as a concrete, fully working example of the pattern
- Scales with team size: new feature = new bounded context directory; no
  existing code touched

**Cons:**

- Higher initial boilerplate per feature (Command/Query class + Handler + DTO)
- Steeper onboarding for developers unfamiliar with hexagonal/CQRS

### Option 3 — DDD lite

**Architecture:** `Domain/` and `Repository/` layers, but no strict
`Application/Infrastructure` separation. Services call repositories directly; no
command/query bus.

**Pros:**

- Intermediate complexity; faster than full hexagonal for simple features

**Cons:**

- Boundary enforcement is inconsistent in practice — teams drift toward the flat
  service layer pattern under deadline pressure
- No mechanical guard (PHPStan cannot detect "service imports Doctrine" without
  explicit layer configuration)
- Not a named, well-documented pattern — onboarding requires explaining the
  custom rules

## Decision

**Full hexagonal with Symfony Messenger CQRS.** Each bounded context contains
`Domain/`, `Application/`, `Infrastructure/`, and `Presentation/` sub-layers.
Commands and Queries are plain PHP `readonly` classes; handlers implement
`MessageHandlerInterface`.

**Doctrine mapping:** Domain entities carry no Doctrine ORM attributes — full
domain purity is the default. The event sourcing architecture adopted in
ADR-007 enforces this structurally: domain aggregates (`User`, `Email`) are
pure PHP objects reconstituted from event streams; persistence concerns live
exclusively in `Infrastructure/` (e.g. `UserProjectionOrmEntity` is a Doctrine
ORM read-model entity). For bounded contexts that do not use event sourcing,
the same purity is achieved by placing mapping attributes on dedicated ORM
entities in `Infrastructure/` rather than on domain classes.

## Consequences

- Every new feature starts with a bounded context directory and four sub-layers
- Domain and Application layers must not import Symfony, Doctrine, or HTTP
  components — PHPStan enforces this at CI time
- `SharedKernel/` contains cross-cutting infrastructure: `QueryBus` interface, base
  `DomainException`, shared value objects
- Test structure mirrors `src/`: `tests/{Context}/Presentation/` for functional
  (HTTP-level), `tests/{Context}/Application/` for unit (handler logic)
- The `HealthCheck` bounded context (`src/HealthCheck/`) is the canonical
  reference implementation: it contains a Domain DTO, an Application Query and
  Handler, and a Presentation Controller — a complete walkthrough of the full
  pattern
- Domain purity is the default: domain aggregates carry no persistence
  annotations; Doctrine ORM entities live in `Infrastructure/` and act as
  read-model projections
- The flat service alternative was rejected because it requires full rewrites —
  not refactors — when domain complexity grows; the one-time boilerplate cost of
  hexagonal is lower than the accumulated cost of a future rewrite
