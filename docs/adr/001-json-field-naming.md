# ADR-001: JSON Field Naming Convention

**Status:** Accepted<br> **Deciders:** Tech Lead

## Context

All HTTP API responses serialise PHP objects to JSON. The serialisation field
names must follow a single, documented convention to be consistent across all
endpoints and understandable to API consumers without a separate name-mapping
document.

The convention applies to:

- Response body field names (`{"firstName": "Alice"}`)
- Request body field names (same contract — consumers use the same names to send
  data as they receive)
- Route parameters (`/users/{userId}`)
- Query parameters (`?sortBy=createdAt`)

## Options Considered

### Option 1 — `snake_case`

Field names follow the natural PHP and PostgreSQL naming convention
(`first_name`, `created_at`).

**Pros:**

- No Symfony Serializer configuration needed — the default serialiser does not
  rename properties
- Consistent with PostgreSQL column names and some REST APIs (GitHub v3 legacy,
  Stripe legacy)

**Cons:**

- JavaScript frontends must map `first_name` -> `firstName` at every call site
- Inconsistent with the majority of modern REST API conventions and OpenAPI
  tooling examples
- Leaks database/PHP internal naming into the public API contract

### Option 2 — `camelCase` ✓ Selected

Field names follow JavaScript's native naming convention (`firstName`,
`createdAt`).

**Pros:**

- Symfony Serializer serialises camelCase PHP properties to camelCase JSON by
  default — no `CamelCaseToSnakeCaseNameConverter` or extra configuration needed
- API consumers (JavaScript frontends, mobile apps) work with camelCase natively
  — no client-side property mapping
- Aligns with Google APIs, Stripe modern API, and the OpenAPI examples used by
  NelmioApiDocBundle
- PostgreSQL column naming (`snake_case`) is an internal persistence concern;
  the API contract should not expose it

**Cons:**

- PHP developers used to snake_case properties must write `firstName` in their
  DTO classes (minor friction)

### Option 3 — `PascalCase`

`FirstName`, `CreatedAt`. Uncommon outside XML-derived formats.

**Pros:**

- None relevant to a JSON REST API

**Cons:**

- Unfamiliar to JSON API consumers
- Not supported by standard OpenAPI tooling conventions

## Decision

**camelCase for all JSON field names** — request bodies, response bodies, route
parameters, and query parameters.

## Consequences

- All response DTOs use camelCase property names (`firstName`, `createdAt`,
  `userId`)
- Request body JSON must use camelCase (`{"firstName": "Alice"}`)
- Route parameters follow camelCase (`/users/{userId}`, `/orders/{orderId}`)
- Database snake_case columns (`first_name`) are mapped in Doctrine ORM — the
  difference between persistence naming and API naming is internal and invisible
  to API consumers
- PHPStan with `phpstan/phpstan-symfony` will flag Serializer misconfigurations
  at static-analysis time if naming converters are introduced inconsistently
- NelmioApiDocBundle generates OpenAPI schemas with camelCase field names
  automatically — no manual schema annotation is required to achieve consistency
