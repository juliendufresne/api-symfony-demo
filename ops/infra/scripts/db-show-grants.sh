#!/usr/bin/env bash
# db-show-grants.sh
#
# Connects to the database as the admin user and prints a consolidated view of
# every table-level privilege held by the app user. Reflects live database state —
# always accurate regardless of what the migration files say.
#
# Usage:
#   scripts/db-show-grants.sh <env>
#
#   <env>  production | staging | preview
#
# Required environment variables:
#   PROJECT_NAME  Project name matching the Terraform deployment (e.g. my-project)
#   AWS_REGION    AWS region where SSM parameters live (e.g. us-east-1)
#
# Prerequisites:
#   aws   AWS CLI v2, configured with credentials that can read ADMIN_DATABASE_URL
#   psql  PostgreSQL client — available in the postgres:18-alpine image or via
#         brew install libpq / apt install postgresql-client

set -euo pipefail

# ─── Constants / globals ──────────────────────────────────────────────────────

BOLD=''
GREEN=''
YELLOW=''
RED=''
RESET=''
if [[ -t 1 ]]
then
    BOLD=$'\033[1m'
    GREEN=$'\033[38;2;0;200;0m'
    YELLOW=$'\033[38;2;220;165;0m'
    RED=$'\033[38;2;200;0;0m'
    RESET=$'\033[0m'
fi
readonly BOLD GREEN YELLOW RED RESET

# ─── Functions ────────────────────────────────────────────────────────────────

#--------------------------------------------------
# Function:
#   db_show_grants::usage
#
# Description:
#   Print usage information to stderr and exit 1.
#
# Arguments:
#   N/A
#
# Returns:
#   Exits with code 1
#
# Outputs:
#   Writes usage text to stderr
#
# Globals:
#   N/A
#
# Side Effects:
#   N/A
#
# Example:
#   db_show_grants::usage
#--------------------------------------------------
db_show_grants::usage() {
    printf 'Usage: %s <env>\n' "$(basename "$0")" >&2
    printf '\n' >&2
    printf '  env  production | staging | preview\n' >&2
    printf '\n' >&2
    printf 'Required environment variables:\n' >&2
    printf '  PROJECT_NAME  Project name matching the Terraform deployment\n' >&2
    printf '  AWS_REGION    AWS region where SSM parameters live\n' >&2
    exit 1
}
readonly -f db_show_grants::usage

#--------------------------------------------------
# Function:
#   db_show_grants::check_deps
#
# Description:
#   Verify that aws and psql are available on PATH.
#
# Arguments:
#   N/A
#
# Returns:
#   0 when both tools are present
#   1 when either is missing
#
# Outputs:
#   Writes an error message to stderr for each missing tool
#
# Globals:
#   N/A
#
# Side Effects:
#   N/A
#
# Example:
#   db_show_grants::check_deps
#--------------------------------------------------
db_show_grants::check_deps() {
    local -i missing=0

    if ! command -v aws &>/dev/null
    then
        printf '%sError:%s aws CLI not found — install AWS CLI v2 and configure credentials\n' "${RED}" "${RESET}" >&2
        missing=1
    fi

    if ! command -v psql &>/dev/null
    then
        printf '%sError:%s psql not found — brew install libpq  /  apt install postgresql-client\n' "${RED}" "${RESET}" >&2
        missing=1
    fi

    return "${missing}"
}
readonly -f db_show_grants::check_deps

#--------------------------------------------------
# Function:
#   db_show_grants::fetch_dsn <project> <env> <region>
#
# Description:
#   Reads ADMIN_DATABASE_URL from SSM Parameter Store and prints it to
#   stdout. The caller captures it and must treat it as a secret.
#
# Arguments:
#   <project>  Project name (PROJECT_NAME)
#   <env>      Environment  (production | staging | preview)
#   <region>   AWS region
#
# Returns:
#   0 on success
#   Non-zero when the aws CLI call fails (e.g. no credentials, param missing)
#
# Outputs:
#   Prints the DSN string to stdout
#   Writes error messages to stderr
#
# Globals:
#   N/A
#
# Side Effects:
#   N/A
#
# Example:
#   dsn=$(db_show_grants::fetch_dsn my-project production us-east-1)
#--------------------------------------------------
db_show_grants::fetch_dsn() {
    local env
    local project
    local region

    project="$1"
    env="$2"
    region="$3"

    aws ssm get-parameter \
        --name "/${project}/${env}/ADMIN_DATABASE_URL" \
        --with-decryption \
        --query 'Parameter.Value' \
        --output text \
        --region "${region}"
}
readonly -f db_show_grants::fetch_dsn

#--------------------------------------------------
# Function:
#   db_show_grants::app_user <env>
#
# Description:
#   Returns the deterministic app username for the given environment.
#   Usernames follow the convention app_<env> (e.g. app_production).
#
# Arguments:
#   <env>  production | staging | preview
#
# Returns:
#   0 always
#
# Outputs:
#   Prints the username to stdout
#
# Globals:
#   N/A
#
# Side Effects:
#   N/A
#
# Example:
#   user=$(db_show_grants::app_user production)   # → app_production
#--------------------------------------------------
db_show_grants::app_user() {
    printf 'app_%s' "$1"
}
readonly -f db_show_grants::app_user

#--------------------------------------------------
# Function:
#   db_show_grants::run <dsn> <app_user>
#
# Description:
#   Connects to the database using the given DSN and prints a table of
#   every privilege the app user holds, grouped by schema and table.
#   The DSN uses admin credentials (SELECT on information_schema is
#   available to any connected role).
#
# Arguments:
#   <dsn>       Admin DATABASE_URL connection string
#   <app_user>  App role name to audit (e.g. app_production)
#
# Returns:
#   0 on success
#   Non-zero when psql cannot connect or the query fails
#
# Outputs:
#   Prints the grant table to stdout
#   Writes psql errors to stderr
#
# Globals:
#   N/A
#
# Side Effects:
#   Opens and closes a database connection
#
# Example:
#   db_show_grants::run "$ADMIN_DSN" app_production
#--------------------------------------------------
db_show_grants::run() {
    local app_user
    local dsn

    dsn="$1"
    app_user="$2"

    psql "${dsn}" --no-password --tuples-only --expanded --command "
SELECT
    table_schema                                              AS schema,
    table_name                                                AS table,
    string_agg(privilege_type, ', ' ORDER BY privilege_type)  AS privileges
FROM information_schema.role_table_grants
WHERE grantee = '${app_user}'
  AND table_schema NOT IN ('information_schema', 'pg_catalog')
GROUP BY table_schema, table_name
ORDER BY table_schema, table_name;
"
}
readonly -f db_show_grants::run

# ─── Main ─────────────────────────────────────────────────────────────────────

#--------------------------------------------------
# Function:
#   db_show_grants::main <env>
#
# Description:
#   Entry point: validates arguments and prerequisites, fetches the
#   admin DSN from SSM, then prints the live grant table for the app
#   user in the given environment.
#
# Arguments:
#   <env>  production | staging | preview
#
# Returns:
#   0 on success
#   1 on bad arguments, missing tools, or query failure
#
# Outputs:
#   Prints a header and the grant table to stdout
#   Writes error messages to stderr
#
# Globals:
#   BOLD    (read)
#   GREEN   (read)
#   YELLOW  (read)
#   RESET   (read)
#
# Side Effects:
#   Reads from AWS SSM Parameter Store
#   Opens a database connection
#
# Example:
#   db_show_grants::main production
#--------------------------------------------------
db_show_grants::main() {
    local app_user
    local dsn
    local env
    local project
    local region

    if [[ "${1:-}" =~ ^(-h|--help)$ ]]
    then
        db_show_grants::usage
    fi

    env="${1:-}"
    case "${env}" in
        production|staging|preview) ;;
        *) db_show_grants::usage ;;
    esac

    project="${PROJECT_NAME:?PROJECT_NAME is not set — export it before running this script}"
    region="${AWS_REGION:-us-east-1}"

    db_show_grants::check_deps

    app_user="$(db_show_grants::app_user "${env}")"

    printf '%sReading ADMIN_DATABASE_URL from SSM (/%s/%s)…%s\n' \
        "${YELLOW}" "${project}" "${env}" "${RESET}"

    dsn="$(db_show_grants::fetch_dsn "${project}" "${env}" "${region}")"

    printf '\n%s%sLive table grants for %s in %s%s\n\n' \
        "${BOLD}" "${GREEN}" "${app_user}" "${env}" "${RESET}"

    db_show_grants::run "${dsn}" "${app_user}"
}
readonly -f db_show_grants::main

# ─── Execute ──────────────────────────────────────────────────────────────────

[[ "${BASH_SOURCE[0]}" == "$0" ]] || return 0

db_show_grants::main "$@"
