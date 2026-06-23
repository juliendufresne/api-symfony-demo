# ADR-005: API Versioning Strategy

**Status:** Accepted<br> **Deciders:** Tech Lead

---

## Context

The project is a public-facing REST API served on a dedicated subdomain
(`api.domain.com`). Any breaking change to a response shape, required field, or
endpoint path is a contract violation that can break clients. A versioning
strategy must be chosen before the first business endpoint is published so the
approach is consistent from day one.

The strategy must answer:

1. Where is the version expressed?
2. Which routes carry a version and which do not?
3. How are old versions deprecated and removed?

## Options Considered

### Option 1 — URL path versioning (`/v1/`) ✓ Selected

The version is a segment of the URL: `/v1/users`, `/v1/orders`. The API is
served on a dedicated subdomain (`api.domain.com`), so there is no need for an
`/api` path prefix — the subdomain already scopes all traffic.

**Pros:**

- Explicit and visible in logs, browser history, and curl commands — no hidden
  header negotiation
- Easy to route at the load balancer or Symfony router level
- No client SDK knowledge required; any HTTP client works transparently
- The OpenAPI spec path prefix makes multi-version documentation trivial

**Cons:**

- URLs are "not pure REST" (version is a resource concern, not a path concern) —
  this is a theoretical objection; pragmatically URL versioning is the industry
  standard

### Option 2 — `Accept` header versioning

The version is expressed via media type:
`Accept: application/vnd.api+json; version=2`.

**Pros:**

- Keeps URLs "clean" according to REST theory

**Cons:**

- Requires clients to set a custom `Accept` header, which many HTTP clients and
  frameworks do not do by default
- Invisible in logs without middleware that logs headers
- Harder to test with a browser
- NelmioApiDocBundle route pattern matching is harder to scope by header

### Option 3 — No versioning

Ship `/api/` routes with no version. Make breaking changes by negotiation with
clients.

**Pros:**

- Zero routing overhead

**Cons:**

- Impossible to make breaking changes once clients are in production
- Incompatible with having multiple consumer teams on different release cadences

## Decision

**URL path versioning with `/v1/` prefix for all business API routes.**

The API is deployed on a dedicated subdomain (`api.domain.com`). The subdomain
already distinguishes API traffic from web traffic, making an `/api/` path
segment redundant.

Health and platform endpoints (`/health`) are excluded — they are load balancer
probes, not versioned API resources.

### Routing convention

Business API controllers carry a class-level `#[Route]` attribute with the
version prefix:

```php
#[Route('/v1')]
final class CreateUserController extends AbstractController
{
    #[Route('/users', name: 'api.users.create', methods: ['POST'])]
    public function __invoke(Request $request): JsonResponse { ... }
    // Resolves to: POST /v1/users
}
```

Platform controllers (health, readiness) do **not** carry the prefix:

```php
final class GetHealthCheckController extends AbstractController
{
    #[Route('/health', name: 'app.health', methods: ['GET'])]
    public function __invoke(): JsonResponse { ... }
    // Resolves to: GET /health
}
```

This convention is enforced at code review — controllers that define business
resources must include the version prefix at the class level.

### Deprecation and removal policy

1. A version is deprecated by adding `Deprecation` and `Sunset` response headers
   per RFC 8594 to every response on that version's routes.
2. Clients have a minimum of **6 months** from the first `Deprecation` header
   before the version is removed.
3. A new ADR documents each version retirement.

## Consequences

- All new business endpoint URLs start with `/v1/`
- `/health` remains at `/health` (no version)
- NelmioApiDocBundle `path_patterns` matches `^/v` to include versioned routes
- OpenAPI spec is served at `/doc.json` (no `/api/` prefix)
- When `v2` is introduced, a new `#[Route('/v2')]` class-level prefix is used;
  `v1` routes remain in place until retired
- Clients that pin to `/v1/` are protected from `v2` breaking changes
