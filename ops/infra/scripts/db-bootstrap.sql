-- db-bootstrap.sql
--
-- Idempotent bootstrap script: creates the admin and app PostgreSQL roles and
-- sets up schema ownership and access. Run as the master user; safe to re-run —
-- all statements are NO-OP if state is already correct.
--
-- Run with psql:
--
--   psql "$MASTER_DATABASE_URL" \
--     -v admin_user="$DB_ROLE_ADMIN" \
--     -v admin_password="$DB_ROLE_ADMIN_PASSWORD" \
--     -v app_user="$DB_ROLE_APP" \
--     -v app_password="$DB_ROLE_APP_PASSWORD" \
--     -v schema_name="$DB_SCHEMA" \
--     -f scripts/db-bootstrap.sql
--
-- Required psql variables:
--   admin_user        Admin role name
--   admin_password    Admin role password
--   app_user          App role name
--   app_password      App role password
--   schema_name       Dedicated schema name — never 'public'
--   grant_create_db   'on' to GRANT CREATE ON DATABASE to admin_user; 'off' otherwise.
--                     Set to 'on' to let admin_user create additional schemas
--                     without master credentials.
--
-- Privilege model after this script runs:
--   admin_xxx  Owns the database and schema; CREATE/DROP/ALTER TABLE, GRANT
--   app_xxx    CONNECT to database, USAGE on schema; table-level grants come from migrations
--   public     No access to public schema (all privileges revoked)
--   admin_xxx  (grant_create_db=on only) additional CREATE ON DATABASE privilege

\set ON_ERROR_STOP on

SELECT current_database() AS current_db \gset

-- ── Roles ─────────────────────────────────────────────────────────────────────

SELECT EXISTS(SELECT FROM pg_roles WHERE rolname = :'admin_user') AS admin_role_exists \gset
\if :admin_role_exists
\echo 'Role already exists (skipped): ' :'admin_user'
\else
CREATE ROLE :"admin_user" LOGIN PASSWORD :'admin_password';
\echo 'Created role: ' :'admin_user'
\endif

SELECT EXISTS(SELECT FROM pg_roles WHERE rolname = :'app_user') AS app_role_exists \gset
\if :app_role_exists
\echo 'Role already exists (skipped): ' :'app_user'
\else
CREATE ROLE :"app_user" LOGIN NOINHERIT NOCREATEDB NOCREATEROLE NOBYPASSRLS PASSWORD :'app_password';
\echo 'Created role: ' :'app_user'
-- Zero-access baseline: strip all DB-level access, then re-grant CONNECT only.
-- Also explicitly block access to the public schema.
-- Skipped on re-runs so migrations own the privilege lifecycle from this point.
REVOKE ALL ON DATABASE :"current_db" FROM :"app_user";
GRANT CONNECT ON DATABASE :"current_db" TO :"app_user";
REVOKE ALL ON SCHEMA public FROM :"app_user";
\endif

-- ── Database ownership + access ───────────────────────────────────────────────

-- Prevent any unlisted role from connecting or creating temp tables.
REVOKE ALL ON DATABASE :"current_db" FROM PUBLIC;

-- Both roles must be able to connect to the database before they can use any schema.
GRANT CONNECT ON DATABASE :"current_db" TO :"admin_user";
GRANT CONNECT ON DATABASE :"current_db" TO :"app_user";

-- Transfer ownership from the master user to admin_user so migrations and schema
-- management work with admin credentials alone.
ALTER DATABASE :"current_db" OWNER TO :"admin_user";

-- ── Public schema: revoke default open access ─────────────────────────────────
-- PostgreSQL grants USAGE and (pre-15) CREATE on public to every role by default.
-- Revoke both to prevent accidental object creation and access outside the
-- dedicated schema.

REVOKE ALL ON SCHEMA public FROM PUBLIC;

-- ── Dedicated schema ──────────────────────────────────────────────────────────

CREATE SCHEMA IF NOT EXISTS :"schema_name" AUTHORIZATION :"admin_user";
\echo 'Schema ready: ' :'schema_name'

-- Non-public schemas carry no PUBLIC access by default; this makes the intent explicit.
REVOKE ALL ON SCHEMA :"schema_name" FROM PUBLIC;

-- USAGE on the schema lets the app role look up objects inside it (required before
-- any table-level SELECT/INSERT/UPDATE grants from migrations can take effect).
GRANT USAGE ON SCHEMA :"schema_name" TO :"app_user";

-- ── Default privileges ─────────────────────────────────────────────────────────
-- Applied only on first creation of the app role.
-- Revoke any implicit PUBLIC or app_user access to future objects the admin creates
-- in this schema. Migrations issue explicit per-object grants (grantTableLevelPrivileges,
-- grantSequencePrivileges, grantTypePrivileges) — no default grant to app_user is needed.

\if :app_role_exists
-- (app role pre-existed — migrations own the privilege lifecycle)
\else
ALTER DEFAULT PRIVILEGES FOR ROLE :"admin_user" IN SCHEMA :"schema_name"
  REVOKE ALL ON TABLES FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE :"admin_user" IN SCHEMA :"schema_name"
  REVOKE ALL ON SEQUENCES FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE :"admin_user" IN SCHEMA :"schema_name"
  REVOKE ALL ON FUNCTIONS FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE :"admin_user" IN SCHEMA :"schema_name"
  REVOKE ALL ON TYPES FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE :"admin_user" IN SCHEMA :"schema_name"
  REVOKE ALL ON TABLES FROM :"app_user";
ALTER DEFAULT PRIVILEGES FOR ROLE :"admin_user" IN SCHEMA :"schema_name"
  REVOKE ALL ON SEQUENCES FROM :"app_user";
ALTER DEFAULT PRIVILEGES FOR ROLE :"admin_user" IN SCHEMA :"schema_name"
  REVOKE ALL ON FUNCTIONS FROM :"app_user";
ALTER DEFAULT PRIVILEGES FOR ROLE :"admin_user" IN SCHEMA :"schema_name"
  REVOKE ALL ON TYPES FROM :"app_user";
\endif

-- ── Create-schema privilege (optional) ────────────────────────────────────────

-- GRANT CREATE ON DATABASE lets admin_user create additional schemas without the
-- master user. Enabled by setting grant_create_db=on.

SELECT (:'grant_create_db' = 'on') AS do_grant_create_db \gset
\if :do_grant_create_db
GRANT CREATE ON DATABASE :"current_db" TO :"admin_user";
\echo 'Granted CREATE on database to: ' :'admin_user'
\endif

\echo 'Bootstrap complete.'
