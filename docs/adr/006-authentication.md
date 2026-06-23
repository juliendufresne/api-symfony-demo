# ADR-006: Authentication Mechanism

**Status:** Accepted<br> **Deciders:** Tech Lead

## Context

The API needs to authenticate requests on protected endpoints. The first
protected resource is `GET /v1/users`. Choices considered:

- **JWT (stateless)** — tokens are self-contained, no server-side session
  storage, works naturally with stateless ECS Fargate tasks.
- **API key** — simpler but no standard way to embed claims (roles, expiry);
  revocation requires database lookups on every request.
- **OAuth 2.0 + OIDC** — appropriate when a third-party identity provider or
  delegated access (third-party clients) is in scope. Adds significant
  infrastructure complexity today.
- **Session-based** — incompatible with stateless containers and horizontal
  scaling without sticky sessions or shared session storage.

## Decision

Use **JWT (RS256)** issued by this API itself via
`lexik/jwt-authentication-bundle`.

- **Signing algorithm**: RS256 (asymmetric). The private key signs tokens; the
  public key verifies them. Allows future token verification by other services
  without sharing the secret.
- **Access token TTL**: 3600 seconds (1 hour). Suitable for server-to-server and
  developer-tool clients. Reduce to 900 s when a browser SPA is added and a
  refresh flow is implemented.
- **Refresh tokens**: deliberately deferred. The
  `gesdinet/jwt-refresh-token-bundle` integration will be added when the first
  browser client requires it. Until then, clients re-authenticate by calling the
  login endpoint before expiry.
- **Key storage**: RSA key pair generated locally and gitignored
  (`config/jwt/*.pem`). In ECS (all environments), `JWT_SECRET_KEY` and
  `JWT_PUBLIC_KEY` are injected as **raw PEM content** from SSM Parameter Store,
  not as file paths. `JWT_PASSPHRASE` is also injected from SSM. See
  `docs/runbooks/jwt-keys.md` for generation and rotation procedures. `var/` is
  a tmpfs mount in ECS Fargate — never use it for key storage. `var/share/` is
  for user-generated content on EFS, not credentials.

## Firewall configuration

```
/health      → PUBLIC_ACCESS          (ALB / uptime probe)
/doc         → PUBLIC_ACCESS          (Swagger UI — dev environment only)
/v1/auth/*   → PUBLIC_ACCESS          (login, register)
/*           → IS_AUTHENTICATED_FULLY (all other routes require a valid JWT)
```

## Auth endpoints

Both endpoints are implemented and publicly accessible under `/v1/auth/`:

- `POST /v1/auth/login` — accepts `{"email": "...", "password": "..."}` and
  returns `{"token": "<jwt>"}` on success. Handled by Symfony Security's
  `json_login` mechanism; `LoginController` exists for OpenAPI documentation only.
- `POST /v1/auth/register` — creates a new user account and returns the created
  user. Handled by `RegisterUserController`.

For development, a JWT can be issued without HTTP using:

```bash
make jwt-token email=alice@example.com
```

## Key rotation

1. Generate a new key pair and push PEM content to SSM. See
   `docs/runbooks/jwt-keys.md` for the full procedure.
2. Deploy — new tokens use the new key; clients with valid old tokens will
   receive 401 after the old TTL expires (up to 1 hour).
3. If immediate revocation is required, deploy with the new key and force
   re-authentication by invalidating sessions or notifying clients.

## Consequences

- All `/v1/*` routes that are not under `/v1/auth/` require a valid Bearer token
  in the `Authorization` header.
- CI pipelines that call protected endpoints must generate a test JWT before
  running functional tests.
- Key generation must be part of `make install` (automated) and CI bootstrap.
