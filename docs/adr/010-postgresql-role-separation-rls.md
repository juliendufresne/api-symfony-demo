# ADR-010: PostgreSQL Role Separation and Row-Level Security

**Status:** Accepted<br> **Deciders:** Tech Lead

## Context

A single database role with full DDL and DML privileges is the default in most
PHP/Symfony setups. This creates an unnecessarily large blast radius: a SQL injection
vulnerability or misconfigured query executed at runtime could DROP tables, ALTER
schema, or exfiltrate data across tenants.

The production environment runs on AWS ECS Fargate where the database credentials are
injected from SSM Parameter Store. There is an opportunity to provision two distinct
roles from the start rather than retrofitting least-privilege later.

## Options Considered

### Option 1 — Single role (admin = app)

**Pros:**

- Zero configuration overhead; one set of credentials

**Cons:**

- Any runtime SQL injection can execute DDL
- No database-level enforcement of data isolation (all rows visible to all queries)

### Option 2 — Two roles + Row-Level Security

**Pros:**

- `DB_ROLE_ADMIN` (DDL, migrations) and `DB_ROLE_APP` (DML only, runtime) are
  provisioned separately; the running application never holds DROP/ALTER privileges
- RLS policies enforce data access at the database level, independent of application logic
- Blast radius of a compromised runtime credential is limited to SELECT/INSERT/UPDATE/DELETE
  on explicitly granted tables
- Idempotent bootstrap script (`ops/infra/scripts/db-bootstrap.sql`) runs before every
  deploy — safe to re-run

**Cons:**

- Every `CREATE TABLE` migration must call `grantTableLevelPrivileges()` explicitly or the
  app role cannot access the new table
- CI must bootstrap both roles before running integration and functional tests

## Decision

**Two PostgreSQL roles per environment plus Row-Level Security.** Roles are created by
`ops/infra/scripts/db-bootstrap.sql`, which runs as the master user before every deploy.
Table-level grants are managed exclusively through migration helpers in
`src/SharedKernel/Infrastructure/Doctrine/Migration/`.

## Consequences

- `DB_ROLE_ADMIN` owns the schema and has CREATE/DROP/ALTER privileges; used only by
  Doctrine Migrations at deploy time
- `DB_ROLE_APP` has CONNECT on the database and USAGE on the schema; table-level
  SELECT/INSERT/UPDATE/DELETE grants are issued per table by migrations
- Every migration that creates a table **must** call
  `$this->grantTableLevelPrivileges('table', TablePrivilege::SELECT, ...)` in `up()` and
  `$this->revokeTableLevelPrivileges(...)` in `down()` — this is a required project convention
- `AbstractMigration` (`src/SharedKernel/Infrastructure/Doctrine/Migration/AbstractMigration.php`)
  injects `$appUser` and `$schema` at construction time (via `MigrationFactory`) so
  migration files stay free of environment-specific strings
- RLS policies are created via `$this->enableRowLevelSecurity()` and `$this->createPolicy()`
  helpers with typed `RlsPolicyCommand` / `RlsPolicyType` enums — raw SQL policy strings
  are not allowed
- `TRUNCATE`, `REFERENCES`, and `TRIGGER` privileges are blocked for `DB_ROLE_APP`;
  only SELECT, INSERT, UPDATE, and DELETE are permitted (`TablePrivilege` enum)
- CI bootstraps both roles via `ops/infra/scripts/db-bootstrap.sql` before running
  integration tests
- The public schema is fully revoked for all roles; all objects live in the dedicated
  per-environment schema (`DB_SCHEMA` env var)
