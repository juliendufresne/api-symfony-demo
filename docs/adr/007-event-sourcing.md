# ADR-007: Event Sourcing for the User Bounded Context

**Status:** Accepted<br> **Deciders:** Tech Lead

## Context

The User BC initially used a plain Doctrine ORM entity as the sole persistence mechanism.
That approach gives no audit trail and no way to reconstruct past states. As the system
expands to Order and Payment contexts, a reusable pattern for auditability and temporal
querying is needed before those teams build on top of the kernel.

The User BC is small enough to serve as a low-risk pilot.

## Decision

Adopt **event sourcing** for the User BC.

- `user_events` is the append-only source of truth. Every state change is recorded as an
  immutable JSONB document identified by `(aggregate_type, aggregate_id, version)`.
- `user_projections` is a Doctrine-backed **read model** populated asynchronously by
  Symfony Messenger. It replaces the former `users` table.
- SharedKernel abstractions (`AggregateRoot`, `DomainEvent`, `EventStoreInterface`) are
  stable interfaces for future BCs to extend.
- Symfony Messenger's Doctrine transport (`doctrine://default`) is used for the async
  projection worker — no new technology.
- A second aggregate stream, `email_events`, serialises the email-uniqueness check.
  The `Email` aggregate (`User/Domain/Aggregate/Email.php`) reserves an email address
  for a 30-second TTL before registration commits, turning the projection-lag race
  into an optimistic-lock failure. Its three events — `EmailReserved`, `EmailClaimed`,
  `EmailReleased` — are stored and replayed via `EmailEventRepositoryInterface` /
  `DoctrineEmailEventRepository`.

## Consequences

### Positive

- Full audit trail: past state is always reproducible by replaying the event stream.
- Write and read paths are decoupled; the projection can be rebuilt at any time without
  touching the event log.
- SharedKernel abstractions are ready for reuse in Order and Payment BCs.

### Negative / Accepted

- The projection is **eventually consistent** — lag is milliseconds under normal load but
  non-zero. Reads immediately after a write may see stale data in production.
- Email uniqueness is enforced at the domain level by the `Email` aggregate: a
  registration handler first reserves the email address (writing an `EmailReserved`
  event) and releases it on failure. Two concurrent registrations for the same address
  produce an `EmailAlreadyUsedException` on the second `reserve()` call, before any
  user event is written. The unique index on `user_projections.email` remains as a
  defence-in-depth constraint.
- The cost of replaying the event stream grows linearly with the stream length.
  Snapshotting is deferred until stream lengths justify it.
- PHPStan and Deptrac rules require updates for every new Application sub-layer.
