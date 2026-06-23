# ADR-011: HTTP Error Responses — RFC 9457 Problem Details

**Status:** Accepted<br> **Deciders:** Tech Lead

## Context

HTTP APIs need a consistent error response format. Without a standard, clients face
diverging shapes (`{"error": "..."}`, `{"message": "..."}`, `{"success": false}`) that
require client-side branching for every integration. PHP/Symfony applications often
return plain JSON error objects or HTML error pages by default.

RFC 9457 ("Problem Details for HTTP APIs") defines a machine-readable format for HTTP
error responses with a dedicated `Content-Type: application/problem+json`. It is an
IETF standard with library support across most platforms.

## Options Considered

### Option 1 — Custom JSON error envelope

**Pros:**

- Full control over shape

**Cons:**

- Non-standard; clients must learn a project-specific format
- No tooling support; OpenAPI tooling cannot infer error semantics

### Option 2 — RFC 9457 Problem Details

**Pros:**

- IETF standard; clients and API gateways recognise `application/problem+json`
- Uniform fields (`type`, `title`, `status`, `detail`) cover all error cases
- Symfony HttpKernel exceptions map naturally to status codes
- `errors` extension field for validation violations fits the `422 Unprocessable Entity`
  pattern without inventing a new envelope

**Cons:**

- Slightly more verbose than `{"error": "..."}` for simple cases

## Decision

**RFC 9457 Problem Details for all API error responses.** The
`ProblemDetailsExceptionSubscriber`
(`src/SharedKernel/Infrastructure/EventSubscriber/ProblemDetailsExceptionSubscriber.php`)
intercepts all `kernel.exception` events and produces a `application/problem+json`
response with priority 10 (runs before Symfony's default exception listener).

## Consequences

- All error responses carry `Content-Type: application/problem+json` and the fields
  `type`, `title`, `status`, `detail`
- Validation errors (HTTP 422) include an `errors` array with `field` and `message`
  per violation; structural constraints are handled by Symfony Validator, business
  invariants by domain exceptions
- Domain exceptions extend
  `App\SharedKernel\Domain\Exception\DomainException` and are mapped to HTTP status
  codes in `ProblemDetailsExceptionSubscriber::DOMAIN_HTTP_CODES`:
  - `NotFoundException` → 404
  - `ConflictException` → 409
  - `UnauthorizedException` → 401
- The subscriber walks the full exception chain via `getPrevious()` to unwrap
  Symfony Messenger's `HandlerFailedException` — domain exceptions thrown inside a
  handler are mapped correctly without special handler code
- Plain JSON error objects (`{"error": "..."}`) and success wrappers (`{"success": true}`)
  are prohibited by project convention
- In debug mode (`APP_ENV=dev`), unexpected exceptions fall through to Symfony's default
  handler so the full stack trace is visible; in production, they produce an opaque
  `500 Internal Server Error` problem document
