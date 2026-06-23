# PII Register

This document identifies all personally identifiable information (PII) stored or
processed by the application. It must be updated whenever a new data field is
introduced.

---

## Current PII fields

| Table   | Column       | PII type           | Retention | Erasure method           |
| ------- | ------------ | ------------------ | --------- | ------------------------ |
| `users` | `email`      | Contact identifier | See below | Anonymise or hard-delete |
| `users` | `id` (UUID)  | Pseudonymous key   | See below | Hard-delete row          |
| `users` | `created_at` | Metadata           | See below | Deleted with row         |

> IP addresses appearing in access logs (Caddy JSON stdout → CloudWatch) may
> constitute PII depending on jurisdiction. See [Logging & PII](#logging--pii).

---

## Data retention policy

| Data category | Retention period         | Action at expiry              |
| ------------- | ------------------------ | ----------------------------- |
| Active user   | While account is active  | No action                     |
| Inactive user | 2 years after last login | Anonymise email, nullify name |
| Deleted user  | 30 days after deletion   | Hard-delete row               |
| Access logs   | 90 days                  | CloudWatch log group expiry   |

Retention is enforced by a Symfony Messenger scheduled message (or cron command)
that runs nightly. **Not yet implemented** — add when the `User` domain gains a
`last_login_at` field and deletion tracking.

---

## Right to erasure (GDPR Article 17)

To erase a user's data:

1. Identify all tables referencing the user's UUID (currently only `users`).
2. Anonymise the `email` column to `deleted+<uuid>@example.invalid` or
   hard-delete the row, depending on whether referential integrity requires the
   UUID to remain.
3. Purge the user's JWT tokens — because tokens are stateless (no server-side
   session store), erasure takes effect naturally when the current token expires
   (≤ 1 hour). If immediate revocation is required, add the UUID to a JWT
   denylist (not yet implemented).
4. Log the erasure request and action for audit purposes.

---

## Logging & PII

- Application logs (Monolog) must never contain email addresses, passwords, or
  JWT payloads. Enforced at code review.
- Caddy access logs include the request path and IP address. CloudWatch log
  group retention is set to 90 days.
- IP anonymisation (masking the last octet) is not yet implemented. Evaluate
  when the service becomes subject to strict GDPR interpretation.

---

## Data processors

The following processors handle personal data. Verify that a Data Processing
Agreement (DPA) is in place with each before going live:

| Processor        | Data shared      | Purpose            |
| ---------------- | ---------------- | ------------------ |
| AWS (RDS)        | All PII fields   | Primary data store |
| AWS (CloudWatch) | Access logs (IP) | Log aggregation    |
| Sentry (TBD)     | Email, user ID   | Error tracking     |

DPAs: AWS covers EU data processing under its DPA addendum. Sentry requires a
separate DPA if processing EU personal data.
