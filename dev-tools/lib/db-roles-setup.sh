#!/usr/bin/env bash
set -euo pipefail

# ─── Guard ────────────────────────────────────────────────────────────────────

[[ "$( type -t db::roles::setup || true )" != 'function' ]] || return 0

# ─── Main ─────────────────────────────────────────────────────────────────────

#--------------------------------------------------
# Function:
#   db::roles::setup [--db-name <name>] <php_env>
#
# Description:
#   Pipes ops/infra/scripts/db-bootstrap.sql to psql as the POSTGRES_USER master
#   account. Creates the admin and app PostgreSQL roles and configures schema
#   ownership and access. Idempotent — safe to re-run.
#
# Arguments:
#   --db-name <name>  (optional) target this database name instead of resolving
#                     it from ops/docker/.env via php_env
#   <php_env>         Environment: 'dev' or 'test'
#
# Returns:
#   0 on success
#   non-zero (psql exit) on failure
#
# Outputs:
#   N/A
#
# Globals:
#   PROJECT_ROOT (read)
#
# Side Effects:
#   Creates roles and the non-public schema in the running db container
#
# Example:
#   db::roles::setup dev
#   db::roles::setup --db-name app_dev_check_migration dev
#   db::roles::setup test
#--------------------------------------------------
db::roles::setup() {
    local custom_db_name
    local DB_ROLE_ADMIN
    local DB_ROLE_ADMIN_PASSWORD
    local DB_ROLE_APP
    local DB_ROLE_APP_PASSWORD
    local DB_SCHEMA
    local php_env

    custom_db_name=''

    if [[ "${1:-}" == '--db-name' ]]
    then
        if [[ $# -lt 2 ]]
        then
            printf 'db::roles::setup: error: --db-name requires a value\n' >&2

            return 1
        fi

        custom_db_name="$2"
        shift 2
    fi

    php_env="$1"

    # shellcheck source=/dev/null
    [[ ! -f "${PROJECT_ROOT}/ops/docker/.env" ]] || source "${PROJECT_ROOT}/ops/docker/.env"
    # shellcheck source=/dev/null
    [[ ! -f "${PROJECT_ROOT}/ops/docker/.env.local" ]] || source "${PROJECT_ROOT}/ops/docker/.env.local"

    if [[ -n "${custom_db_name}" ]]
    then
        docker::db::exec_psql --db-name "${custom_db_name}" \
            -v "admin_user=${DB_ROLE_ADMIN}" \
            -v "admin_password=${DB_ROLE_ADMIN_PASSWORD}" \
            -v "app_user=${DB_ROLE_APP}" \
            -v "app_password=${DB_ROLE_APP_PASSWORD}" \
            -v "schema_name=${DB_SCHEMA}" \
            -v 'grant_create_db=off' \
            < "${PROJECT_ROOT}/ops/infra/scripts/db-bootstrap.sql"
    else
        docker::db::exec_psql --php-env "${php_env}" \
            -v "admin_user=${DB_ROLE_ADMIN}" \
            -v "admin_password=${DB_ROLE_ADMIN_PASSWORD}" \
            -v "app_user=${DB_ROLE_APP}" \
            -v "app_password=${DB_ROLE_APP_PASSWORD}" \
            -v "schema_name=${DB_SCHEMA}" \
            -v 'grant_create_db=off' \
            < "${PROJECT_ROOT}/ops/infra/scripts/db-bootstrap.sql"
    fi
}
[[ -v TEST_FLAG ]] || readonly -f db::roles::setup

# ─── Constants / globals ──────────────────────────────────────────────────────

if [[ -z "${PROJECT_ROOT:-}" ]]
then
    PROJECT_ROOT=
    PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

    [[ -v TEST_FLAG ]] || readonly PROJECT_ROOT
fi

# ─── Imports ──────────────────────────────────────────────────────────────────

# shellcheck source=docker.sh
source "${PROJECT_ROOT}/dev-tools/lib/docker.sh"
