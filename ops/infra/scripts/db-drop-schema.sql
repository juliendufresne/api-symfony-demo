-- db-drop-schema.sql
--
-- Drops a schema. Runs as the admin role using ADMIN_DATABASE_URL. The admin role owns
-- every schema it created, so no master credentials are required.
--
-- Run with psql:
--
--   psql "$ADMIN_DATABASE_URL" \
--     -v schema_name="$DB_SCHEMA" \
--     -f scripts/db-drop-schema.sql
--
-- Required psql variables:
--   schema_name  Schema to drop

\set ON_ERROR_STOP on

DO $$
BEGIN
  EXECUTE format('DROP SCHEMA IF EXISTS %I CASCADE', :'schema_name');
  RAISE NOTICE 'Schema dropped: %', :'schema_name';
END
$$;

\echo 'Schema drop complete.'
