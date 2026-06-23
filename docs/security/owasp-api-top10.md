# OWASP API Security Top 10 — Review

Review against the
[OWASP API Security Top 10 (2023)](https://owasp.org/API-Security/editions/2023/en/0x00-header/).
Updated as features are added.

---

## API1: Broken Object Level Authorization

**Risk**: Endpoint returns or mutates another user's data because the user ID
comes from the request, not the authenticated identity.

**Status**: Partially mitigated. `GET /v1/users/{id}` is an admin-style listing
endpoint; when user-scoped endpoints are added, ownership must be verified via a
dedicated Voter (`$this->denyAccessUnlessGranted(UserVoter::VIEW, $user)`). See
ADR-002 (Voters, not ad-hoc checks).

**Required action**: Add a Voter for each resource type that enforces ownership
before the first user-scoped endpoint ships.

---

## API2: Broken Authentication

**Status**: Mitigated.

- JWT (RS256) via `lexik/jwt-authentication-bundle` (ADR-006).
- Stateless firewall — no session fixation risk.
- Token TTL: 3600 s. Reduce when a browser client is added.
- HTTPS enforced at ALB (ADR-003); HSTS set in production Caddyfile.
- Login endpoint rate-limited (5 req/min — `rate_limiter.yaml`).

---

## API3: Broken Object Property Level Authorization

**Status**: Mitigated.

- Purpose-built read model DTOs (e.g. `UserResponse`) — only explicitly declared
  fields are serialised.
- `#[MapRequestPayload]` on input DTOs — mass assignment is impossible; raw
  request data never touches an entity.
- Serialization convention documented in `docs/201-api.md`.

---

## API4: Unrestricted Resource Consumption

**Status**: Partially mitigated.

- Pagination: `perPage` capped at 100 (`ListUsersController`).
- Rate limiting infrastructure in place (`rate_limiter.yaml`).
- File upload size limits: not applicable yet; add when file upload is
  introduced.
- Request body size limit: Caddy default (10 MB). Evaluate lowering for
  JSON-only endpoints once upload use cases are known.

**Required action**: Apply rate limiter to the login endpoint when implemented.

---

## API5: Broken Function Level Authorization

**Status**: Partially mitigated.

- All `/v1/*` routes require `IS_AUTHENTICATED_FULLY` (security.yaml).
- No admin routes exist yet. When admin endpoints are added, they must live
  under a distinct firewall requiring `ROLE_ADMIN`.

---

## API6: Unrestricted Access to Sensitive Business Flows

**Status**: Partially mitigated.

- Login endpoint rate-limited (5 req/min, sliding window).
- Registration rate-limited (3 req/min) — rate limiter configured, endpoint not
  yet implemented.
- OTP / magic-link flows: not applicable yet.

---

## API7: Server-Side Request Forgery (SSRF)

**Status**: Not yet applicable.

The application makes no outbound HTTP calls triggered by user-controlled input.
When such calls are added, restrict allowed hosts explicitly and reject
private-range IP addresses (`169.254.0.0/16`, `10.0.0.0/8`, etc.).

---

## API8: Security Misconfiguration

**Status**: Mitigated.

- `APP_ENV=prod`, `APP_DEBUG=false` in production (ADR-004 / ECS injection).
- Stack traces suppressed in error responses when `kernel.debug=false`
  (`ProblemDetailsExceptionSubscriber`).
- Security headers: `X-Content-Type-Options`, `X-Frame-Options: DENY`,
  `Referrer-Policy: no-referrer`, `Content-Security-Policy: default-src 'none'`,
  `Permissions-Policy`, `Strict-Transport-Security` — all set in
  `Caddyfile.production`.
- Swagger UI disabled in production (dev-only Twig bundle and route).
- Caddy admin API disabled in production (`admin off`).
- `composer audit` in CI (Session G).

---

## API9: Improper Inventory Management

**Status**: Mitigated.

- URL versioning (`/v1/`) enforced on all business routes (ADR-005).
- Deprecation policy: 6-month window with `Deprecation`/`Sunset` headers per RFC
  8594 (ADR-005).
- OpenAPI spec generated from code via `nelmio/api-doc-bundle`; spec lint in CI
  (Session G).

---

## API10: Unsafe Consumption of APIs

**Status**: Not yet applicable.

The application consumes no third-party APIs today. When integrations are added:
validate all responses against an explicit schema, set HTTP client timeouts,
handle errors without exposing third-party error detail to clients.
