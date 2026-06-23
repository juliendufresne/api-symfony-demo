#!/usr/bin/env bash
set -euo pipefail

# ─── Guard ────────────────────────────────────────────────────────────────────

[[ "$( type -t db::create || true )" != 'function' ]] || return 0

# ─── Main ─────────────────────────────────────────────────────────────────────

#--------------------------------------------------
# Function:
#   db::create [--allow-no-creation] [--db-name <name>] <php_env>
#
# Description:
#   Checks whether the resolved database exists in the running db container
#   and creates it if not. In --allow-no-creation mode (default for make
#   db-create) an already-existing database is treated as success. Without the
#   flag (used by dev-tools/bin/install) distinct exit codes allow the caller to
#   distinguish every outcome.
#
# Arguments:
#   --allow-no-creation  (optional) treat an existing database as success
#   --db-name <name>     (optional) use this name instead of resolving from
#                        ops/docker/.env via php_env
#   <php_env>            Environment: 'dev' or 'test' (used for name resolution
#                        only when --db-name is not supplied)
#
# Returns:
#   0  database created, or already exists in allow-no-creation mode
#   3  psql existence check failed (only without --allow-no-creation)
#   4  database already exists    (only without --allow-no-creation)
#   5  CREATE DATABASE failed     (only without --allow-no-creation)
#
# Outputs:
#   N/A
#
# Globals:
#   N/A
#
# Side Effects:
#   May create the database in the running db container
#
# Example:
#   db::create --allow-no-creation dev
#   db::create --db-name app_dev_check_migration dev
#   db::create test
#--------------------------------------------------
db::create() {
    local allow_no_creation
    local custom_db_name
    local db_name
    local output
    local php_env

    allow_no_creation='false'
    custom_db_name=''

    while [[ "${1:-}" == --* ]]
    do
        case "${1:-}" in
            --allow-no-creation)
                allow_no_creation='true'
                shift
                ;;
            --db-name)
                if [[ $# -lt 2 ]]
                then
                    printf 'db::create: error: --db-name requires a value\n' >&2

                    return 1
                fi

                custom_db_name="$2"
                shift 2
                ;;
            *)
                printf 'db::create: error: unknown option: %s\n' "${1:-}" >&2

                return "${E_ARGS}"
                ;;
        esac
    done

    php_env="${1:-}"

    if [[ -n "${custom_db_name}" ]]
    then
        db_name="${custom_db_name}"
    else
        db_name="$(docker::db::resolve_db_name "${php_env}")"
    fi

    if ! output="$(docker::db::exec_psql --db-name postgres "SELECT 1 FROM pg_database WHERE datname='${db_name}'" 2>&1)"
    then
        printf '%s\n' "${output}" >&2
        if [[ "${allow_no_creation}" == 'true' ]]
        then
            return 1
        fi

        return "${E_SELECT_ERROR}"
    fi

    if [[ "${output}" == '1' ]]
    then
        if [[ "${allow_no_creation}" == 'true' ]]
        then
            return 0
        fi

        return "${E_DB_EXIST}"
    fi

    if ! output="$(docker::db::exec_psql --db-name postgres "CREATE DATABASE ${db_name}" 2>&1)"
    then
        printf '%s\n' "${output}" >&2
        if [[ "${allow_no_creation}" == 'true' ]]
        then
            return 1
        fi

        return "${E_CREATE_ERROR}"
    fi

    return 0
}
[[ -v TEST_FLAG ]] || readonly -f db::create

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
# shellcheck source=exit-codes.sh
source "${PROJECT_ROOT}/dev-tools/lib/exit-codes.sh"
