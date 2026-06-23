-- db-create-schema.sql
--
-- Creates an additional schema and configures access for the admin and app roles.
-- Runs as the admin role using ADMIN_DATABASE_URL — does NOT require master credentials.
-- The admin role must hold GRANT CREATE ON DATABASE, which is established by the bootstrap
-- script (scripts/db-bootstrap.sql with grant_create_db=on).
--
-- Idempotent: CREATE SCHEMA IF NOT EXISTS and ALTER DEFAULT PRIVILEGES are safe to re-run.
--
-- Run with psql:
--
--   psql "$ADMIN_DATABASE_URL" \
--     -v admin_user="$DB_ROLE_ADMIN" \
--     -v app_user="$DB_ROLE_APP" \
--     -v schema_name="$DB_SCHEMA" \
--     -f scripts/db-create-schema.sql
--
-- Required psql variables:
--   admin_user   Admin role name
--   app_user     App role name
--   schema_name  Schema to create

\set ON_ERROR_STOP on

-- ── Schema ────────────────────────────────────────────────────────────────────

DO $$
BEGIN
  EXECUTE format('CREATE SCHEMA IF NOT EXISTS %I AUTHORIZATION %I', :'schema_name', :'admin_user');
  RAISE NOTICE 'Schema ready: %', :'schema_name';
END
$$;

-- ── Schema-level access ───────────────────────────────────────────────────────

DO $$
BEGIN
  EXECUTE format('GRANT USAGE ON SCHEMA %I TO %I', :'schema_name', :'app_user');
END
$$;

-- ── Default privileges ────────────────────────────────────────────────────────

-- Ensures future tables created by admin_user in this schema are automatically
-- accessible to app_user — matches the same safety net in db-bootstrap.sql.
DO $$
BEGIN
  EXECUTE format(
    'ALTER DEFAULT PRIVILEGES FOR ROLE %I IN SCHEMA %I
       GRANT SELECT, INSERT, UPDATE ON TABLES TO %I',
    :'admin_user', :'schema_name', :'app_user'
  );
END
$$;

\echo 'Schema creation complete.'
