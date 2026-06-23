# ADR-012: Observability Stack — Structured Logging, PII Scrubbing, and Sentry

**Status:** Accepted<br> **Deciders:** Tech Lead

## Context

The application runs on ECS Fargate behind an ALB. Logs are the primary observability
signal; error tracking is needed for unhandled exceptions in production. Two competing
constraints apply:

1. **GDPR / privacy** — log payloads must never contain personal data (passwords,
   tokens, email addresses in sensitive contexts). Violations can be costly and are
   hard to detect after the fact.
2. **Debuggability** — each request must be traceable across log lines; errors must
   surface with enough context to investigate without log-diving.

## Decision

Three observability layers are implemented in `src/SharedKernel/Infrastructure/`:

### 1 — Request correlation IDs

`RequestIdSubscriber` runs at priority 512 on `kernel.request`. It reads
`X-Request-ID` (ALB passthrough) or `X-Amzn-Trace-Id` from the incoming request, or
generates a random 32-character hex ID if neither header is present. The ID is stored
as a request attribute (`_request_id`) and echoed back in the response `X-Request-ID`
header.

`RequestIdProcessor` (Monolog) reads the ID from the request attribute and appends it
to every log record's `extra` context, enabling log aggregation queries like
`extra.request_id = "abc123"`.

### 2 — PII scrubbing

`ScrubPiiProcessor` (Monolog) runs on every log record and replaces the values of any
key whose name contains a sensitive token (case-insensitive substring match) with
`[REDACTED]`. The token list covers: `password`, `passwd`, `pass`, `secret`, `token`,
`api_key`, `apikey`, `api_secret`, `access_token`, `refresh_token`, `authorization`,
`auth`, `jwt`, `credentials`.

Scrubbing is applied recursively to both `context` and `extra`. This is the last
defence before a log entry reaches any sink (stdout → CloudWatch, Sentry).

### 3 — Error tracking (Sentry)

`config/packages/sentry.yaml` configures the Sentry SDK under `when@prod` only.
`SENTRY_DSN` is an optional env var (`default::` prefix) — if unset, Sentry is
disabled with no error. `send_default_pii: false` prevents the SDK from attaching user
IP addresses or cookies. Common user-error exceptions (404, 403, 401, 422) are
excluded from Sentry via `ignore_exceptions` to avoid alert fatigue.

## Consequences

- Every log line in production carries `extra.request_id` — cross-referencing a
  request ID from an HTTP response with CloudWatch Logs is a single-field filter
- Sentry receives unhandled exceptions only in production and only when `SENTRY_DSN`
  is set; staging and preview environments can opt in by setting the env var
- PII scrubbing fires before any log sink processes the record — fields named
  `password`, `token`, `jwt`, etc. are never written to CloudWatch or Sentry
- The scrubber uses substring matching: a custom field named `user_password_hash` is
  also scrubbed. New sensitive field names that do not match the token list must be
  added to `ScrubPiiProcessor::SENSITIVE_TOKENS`
- The three layers interact: a request ID that itself contains a sensitive string would
  be scrubbed by `ScrubPiiProcessor` before reaching any external sink
- `APP_VERSION` (optional env var) is forwarded to Sentry as the release identifier
  for source-map and commit tracking
