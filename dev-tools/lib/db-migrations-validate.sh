#!/usr/bin/env bash
set -euo pipefail

# ─── Guard ────────────────────────────────────────────────────────────────────

[[ "$( type -t db::migrations::validate || true )" != 'function' ]] || return 0

# ─── Functions ────────────────────────────────────────────────────────────────

#--------------------------------------------------
# Function:
#   db::migrations::validate::read_git_target_branch
#
# Description:
#   Returns the value of GIT_TARGET_BRANCH from the root .env / .env.local
#   files. Uses grep+sed because the root .env uses Symfony-style ${VAR}
#   interpolation and must not be sourced by bash directly. .env.local
#   overrides .env. Defaults to 'main' when the variable is absent from
#   both files.
#
# Arguments:
#   N/A
#
# Returns:
#   0 always
#
# Outputs:
#   Prints the branch name to stdout
#
# Globals:
#   PROJECT_ROOT (read)
#
# Side Effects:
#   N/A
#
# Example:
#   target="$(db::migrations::validate::read_git_target_branch)"
#--------------------------------------------------
db::migrations::validate::read_git_target_branch() {
    local branch

    branch="$(
        set -a
        # shellcheck source=/dev/null
        [[ ! -f "${PROJECT_ROOT}/.env" ]] || source "${PROJECT_ROOT}/.env"
        # shellcheck source=/dev/null
        [[ ! -f "${PROJECT_ROOT}/.env.local" ]] || source "${PROJECT_ROOT}/.env.local"
        set +a

        printf '%s' "${GIT_TARGET_BRANCH:-}"
    )"

    if [[ -z "${branch}" ]]
    then
        branch='main'
    fi

    printf '%s' "${branch}"
}
[[ -v TEST_FLAG ]] || readonly -f db::migrations::validate::read_git_target_branch

#--------------------------------------------------
# Function:
#   db::migrations::validate::resolve_ref <name>
#
# Description:
#   Resolves a branch name to a git ref suitable for use with git commands.
#   Checks the literal name first; if not found and the name contains no '/',
#   also tries the remote-tracking ref origin/<name>. Falls back to the
#   original name unchanged so that git can report a meaningful error.
#
# Arguments:
#   <name>  Branch name, e.g. 'main' or 'origin/main'
#
# Returns:
#   0 always
#
# Outputs:
#   Prints the resolved ref to stdout
#
# Globals:
#   PROJECT_ROOT (read)
#
# Side Effects:
#   N/A
#
# Example:
#   ref="$(db::migrations::validate::resolve_ref main)"
#--------------------------------------------------
db::migrations::validate::resolve_ref() {
    local name

    name="$1"

    if git -C "${PROJECT_ROOT}" rev-parse --verify "${name}" >/dev/null 2>&1
    then
        printf '%s' "${name}"

        return 0
    fi

    if [[ "${name}" != */* ]]
    then
        if git -C "${PROJECT_ROOT}" rev-parse --verify "origin/${name}" >/dev/null 2>&1
        then
            printf '%s' "origin/${name}"

            return 0
        fi
    fi

    printf '%s' "${name}"
}
[[ -v TEST_FLAG ]] || readonly -f db::migrations::validate::resolve_ref

#--------------------------------------------------
# Function:
#   db::migrations::validate::get_migration_class <migration_file>
#
# Description:
#   Converts a migration file path to its fully-qualified class name.
#
# Arguments:
#   <migration_file>  Relative path, e.g. migrations/Version19700101000000.php
#
# Returns:
#   0 always
#
# Outputs:
#   Prints the FQCN to stdout, e.g. DoctrineMigrations\Version19700101000000
#
# Globals:
#   N/A
#
# Side Effects:
#   N/A
#
# Example:
#   class="$(db::migrations::validate::get_migration_class migrations/Version19700101000000.php)"
#--------------------------------------------------
db::migrations::validate::get_migration_class() {
    local basename
    local file

    file="$1"
    basename="${file##*/}"
    basename="${basename%.php}"

    printf 'DoctrineMigrations\\%s' "${basename}"
}
[[ -v TEST_FLAG ]] || readonly -f db::migrations::validate::get_migration_class

#--------------------------------------------------
# Function:
#   db::migrations::validate::list_migrations_at_ref <ref>
#
# Description:
#   Lists migration files present in the git tree at a given ref, sorted
#   alphabetically. Returns empty output (never fails) when the ref has
#   no migrations directory or does not exist.
#
# Arguments:
#   <ref>  Any git ref: branch name, tag, or commit SHA
#
# Returns:
#   0 always
#
# Outputs:
#   Prints one migration file path per line to stdout
#
# Globals:
#   PROJECT_ROOT (read)
#
# Side Effects:
#   N/A
#
# Example:
#   db::migrations::validate::list_migrations_at_ref main
#--------------------------------------------------
db::migrations::validate::list_migrations_at_ref() {
    local ref

    ref="$1"

    git -C "${PROJECT_ROOT}" ls-tree -r --name-only "${ref}" -- migrations/ | sort || true
}
[[ -v TEST_FLAG ]] || readonly -f db::migrations::validate::list_migrations_at_ref

#--------------------------------------------------
# Function:
#   db::migrations::validate::list_new_migrations <target_branch>
#
# Description:
#   Returns the migration files present in HEAD but absent from
#   <target_branch>, i.e. the migrations that are unique to the current
#   branch.
#
# Arguments:
#   <target_branch>  The branch to compare against (e.g. 'main')
#
# Returns:
#   0 always
#
# Outputs:
#   Prints one migration file path per line to stdout
#
# Globals:
#   N/A
#
# Side Effects:
#   N/A
#
# Example:
#   db::migrations::validate::list_new_migrations main
#--------------------------------------------------
db::migrations::validate::list_new_migrations() {
    local target_branch

    target_branch="$1"

    comm -23 \
        <(db::migrations::validate::list_migrations_at_ref HEAD) \
        <(db::migrations::validate::list_migrations_at_ref "${target_branch}") || true
}
[[ -v TEST_FLAG ]] || readonly -f db::migrations::validate::list_new_migrations

#--------------------------------------------------
# Function:
#   db::migrations::validate::build_database_url <db_name>
#
# Description:
#   Reads DB_ROLE_ADMIN and DB_ROLE_ADMIN_PASSWORD from ops/docker/.env
#   and ops/docker/.env.local, then constructs the admin DATABASE_URL for
#   the given database name.
#
# Arguments:
#   <db_name>  The database name to embed in the URL
#
# Returns:
#   0 always
#
# Outputs:
#   Prints the DATABASE_URL string to stdout
#
# Globals:
#   PROJECT_ROOT (read)
#
# Side Effects:
#   N/A
#
# Example:
#   url="$(db::migrations::validate::build_database_url app_dev_check_migration)"
#--------------------------------------------------
db::migrations::validate::build_database_url() {
    local db_name
    local DB_ROLE_ADMIN
    local DB_ROLE_ADMIN_PASSWORD

    db_name="$1"
    DB_ROLE_ADMIN=''
    DB_ROLE_ADMIN_PASSWORD=''

    # shellcheck source=/dev/null
    [[ ! -f "${PROJECT_ROOT}/ops/docker/.env" ]] || source "${PROJECT_ROOT}/ops/docker/.env"
    # shellcheck source=/dev/null
    [[ ! -f "${PROJECT_ROOT}/ops/docker/.env.local" ]] || source "${PROJECT_ROOT}/ops/docker/.env.local"

    if [[ -z "${DB_ROLE_ADMIN}" ]]
    then
        printf 'check-migrations: error: could not retrieve DB_ROLE_ADMIN from ops/docker/.env files\n' >&2

        return "${E_CONFIG_ERROR}"
    fi

    if [[ -z "${DB_ROLE_ADMIN_PASSWORD}" ]]
    then
        printf 'check-migrations: error: could not retrieve DB_ROLE_ADMIN_PASSWORD from ops/docker/.env files\n' >&2

        return "${E_CONFIG_ERROR}"
    fi

    printf 'postgresql://%s:%s@db:5432/%s?serverVersion=18&charset=utf8' \
        "${DB_ROLE_ADMIN}" "${DB_ROLE_ADMIN_PASSWORD}" "${db_name}"
}
[[ -v TEST_FLAG ]] || readonly -f db::migrations::validate::build_database_url

#--------------------------------------------------
# Function:
#   db::migrations::validate::run_migration <database_url> <direction> <migration_class>
#
# Description:
#   Runs a single Doctrine migration via doctrine:migrations:execute inside
#   the app container.
#
# Arguments:
#   <database_url>     Full PostgreSQL connection URL
#   <direction>        '--up' or '--down'
#   <migration_class>  FQCN, e.g. 'DoctrineMigrations\Version19700101000000'
#
# Returns:
#   Exit status of the doctrine:migrations:execute command
#
# Outputs:
#   Forwards command output to stdout and stderr
#
# Globals:
#   PROJECT_ROOT (read)
#
# Side Effects:
#   Executes SQL inside the running db container via the app container
#
# Example:
#   db::migrations::validate::run_migration 'postgresql://...' --up \
#       'DoctrineMigrations\Version19700101000000'
#--------------------------------------------------
db::migrations::validate::run_migration() {
    local database_url
    local direction
    local migration_class

    database_url="$1"
    direction="$2"
    migration_class="$3"

    docker compose -f "${PROJECT_ROOT}/ops/docker/compose.yaml" exec -T \
        -e APP_ENV=dev \
        -e XDEBUG_MODE=off \
        -e DATABASE_URL="${database_url}" \
        app bin/console doctrine:migrations:execute "${direction}" --no-interaction "${migration_class}"
}
[[ -v TEST_FLAG ]] || readonly -f db::migrations::validate::run_migration

#--------------------------------------------------
# Function:
#   db::migrations::validate::dump_schema <db_name> <output_file>
#
# Description:
#   Dumps the schema-only structure of the application schema from the
#   given database to a file. Filters out pg_dump lines containing
#   randomized privilege tokens (\restrict, \unrestrict) that would
#   cause spurious diff failures. Used to compare state before and after
#   a migration up+down cycle.
#
# Arguments:
#   <db_name>      The database to dump
#   <output_file>  Absolute path where the pg_dump output is written
#
# Returns:
#   Exit status of pg_dump
#
# Outputs:
#   N/A (output is written to the file)
#
# Globals:
#   PROJECT_ROOT (read)
#
# Side Effects:
#   Writes a file at <output_file>
#
# Example:
#   db::migrations::validate::dump_schema app_dev_check_migration /tmp/before.sql
#--------------------------------------------------
db::migrations::validate::dump_schema() {
    local db_name
    local DB_ROLE_ADMIN
    local DB_SCHEMA
    local output_file

    db_name="$1"
    output_file="$2"
    DB_ROLE_ADMIN=''
    DB_SCHEMA=''

    # shellcheck source=/dev/null
    [[ ! -f "${PROJECT_ROOT}/ops/docker/.env" ]] || source "${PROJECT_ROOT}/ops/docker/.env"
    # shellcheck source=/dev/null
    [[ ! -f "${PROJECT_ROOT}/ops/docker/.env.local" ]] || source "${PROJECT_ROOT}/ops/docker/.env.local"

    docker compose -f "${PROJECT_ROOT}/ops/docker/compose.yaml" exec -T db \
        pg_dump -U "${DB_ROLE_ADMIN}" --schema-only -n "${DB_SCHEMA}" "${db_name}" \
        | grep -Ev '\\(restrict|unrestrict)' \
        > "${output_file}"
}
[[ -v TEST_FLAG ]] || readonly -f db::migrations::validate::dump_schema

#--------------------------------------------------
# Function:
#   db::migrations::validate::drop_database <db_name>
#
# Description:
#   Drops the temporary database. Errors are suppressed so that cleanup
#   calls never mask the original failure exit code.
#
# Arguments:
#   <db_name>  The database to drop
#
# Returns:
#   0 always
#
# Outputs:
#   N/A
#
# Globals:
#   N/A
#
# Side Effects:
#   Drops the database in the running db container
#
# Example:
#   db::migrations::validate::drop_database app_dev_check_migration
#--------------------------------------------------
db::migrations::validate::drop_database() {
    local db_name

    db_name="$1"

    docker::db::exec_psql --db-name postgres \
        "DROP DATABASE IF EXISTS ${db_name}" 2>/dev/null || true
}
[[ -v TEST_FLAG ]] || readonly -f db::migrations::validate::drop_database

#--------------------------------------------------
# Function:
#   db::migrations::validate::cleanup <db_name> [dump_file...]
#
# Description:
#   Drops the temporary database and removes any leftover dump files.
#   Designed for the error path; never fails.
#
# Arguments:
#   <db_name>      The database to drop
#   [dump_file...] Zero or more file paths to remove
#
# Returns:
#   0 always
#
# Outputs:
#   N/A
#
# Globals:
#   N/A
#
# Side Effects:
#   Drops the database and removes files
#
# Example:
#   db::migrations::validate::cleanup app_dev_check_migration /tmp/before.sql /tmp/after.sql
#--------------------------------------------------
db::migrations::validate::cleanup() {
    local db_name
    local file

    db_name="$1"
    shift

    db::migrations::validate::drop_database "${db_name}"

    for file in "$@"
    do
        rm -f "${file}"
    done
}
[[ -v TEST_FLAG ]] || readonly -f db::migrations::validate::cleanup

#--------------------------------------------------
# Function:
#   db::migrations::validate::run_target_branch_migrations <database_url> <target_branch>
#
# Description:
#   Runs every migration present on <target_branch> against the temporary
#   database using --up. This establishes the baseline schema state before
#   checking the reversibility of new migrations.
#
# Arguments:
#   <database_url>   Full PostgreSQL connection URL for the temp database
#   <target_branch>  The branch whose migrations form the baseline
#
# Returns:
#   0 on success
#   Non-zero when any migration --up fails
#
# Outputs:
#   Forwards doctrine:migrations:execute output to stdout and stderr
#
# Globals:
#   PROJECT_ROOT (read, via callee)
#
# Side Effects:
#   Executes SQL migrations inside the running db and app containers
#
# Example:
#   db::migrations::validate::run_target_branch_migrations \
#       'postgresql://admin:pass@db:5432/app_dev_check_migration?serverVersion=18&charset=utf8' \
#       main
#--------------------------------------------------
db::migrations::validate::run_target_branch_migrations() {
    local database_url
    local migration_class
    local migration_file
    local target_branch
    local -a old_migrations

    database_url="$1"
    target_branch="$2"

    mapfile -t old_migrations < <(db::migrations::validate::list_migrations_at_ref "${target_branch}" || true)

    for migration_file in "${old_migrations[@]+"${old_migrations[@]}"}"
    do
        migration_class="$(db::migrations::validate::get_migration_class "${migration_file}")"
        db::migrations::validate::run_migration "${database_url}" --up "${migration_class}"
    done
}
[[ -v TEST_FLAG ]] || readonly -f db::migrations::validate::run_target_branch_migrations

#--------------------------------------------------
# Function:
#   db::migrations::validate::bootstrap <custom_db_name> <database_url> <target_branch>
#
# Description:
#   Prepares the temporary database for migration checking. Performs three
#   sequential steps, each with a progress indicator:
#     1. Create the temporary database
#     2. Bootstrap roles and schema
#     3. Run all migrations from <target_branch> to establish baseline state
#   Drops the database before returning on any step failure.
#
# Arguments:
#   <custom_db_name>  The temporary database to create (e.g. app_dev_check_migration)
#   <database_url>    Full PostgreSQL connection URL for the temp database
#   <target_branch>   The branch whose migrations form the baseline
#
# Returns:
#   0 on success
#   E_MIGRATION_PREPARE on any failure
#
# Outputs:
#   Writes progress and error messages to stdout via output.sh
#
# Globals:
#   E_MIGRATION_PREPARE (read)
#
# Side Effects:
#   Creates a PostgreSQL database, bootstraps roles and schema, runs migrations
#
# Example:
#   db::migrations::validate::bootstrap app_dev_check_migration \
#       'postgresql://admin:pass@db:5432/app_dev_check_migration?serverVersion=18&charset=utf8' \
#       main
#--------------------------------------------------
db::migrations::validate::bootstrap() {
    local -i exit_status
    local custom_db_name
    local database_url
    local output
    local target_branch

    custom_db_name="$1"
    database_url="$2"
    target_branch="$3"

    output::print_pending "creating database ${custom_db_name}"

    if ! output="$(db::create --db-name "${custom_db_name}" dev 2>&1)"
    then
        output::print_error "creating database ${custom_db_name}" \
            'check docker is running and the db container is healthy' \
            "${output}"

        return "${E_MIGRATION_PREPARE}"
    fi

    output::print_success "creating database ${custom_db_name}"

    output::print_pending 'setting up roles and schema'

    if ! output="$(db::roles::setup --db-name "${custom_db_name}" dev 2>&1)"
    then
        output::print_error 'setting up roles and schema' \
            'check ops/infra/scripts/db-bootstrap.sql and role configuration' \
            "${output}"
        db::migrations::validate::drop_database "${custom_db_name}"

        return "${E_MIGRATION_PREPARE}"
    fi

    output::print_success 'setting up roles and schema'

    output::print_pending "running ${target_branch} migrations"

    if ! output="$(db::migrations::validate::run_target_branch_migrations "${database_url}" "${target_branch}" 2>&1)"
    then
        output::print_error "running ${target_branch} migrations" \
            "a baseline migration from ${target_branch} failed — check migration SQL" \
            "${output}"
        db::migrations::validate::drop_database "${custom_db_name}"

        return "${E_MIGRATION_PREPARE}"
    fi

    output::print_success "running ${target_branch} migrations"
}
[[ -v TEST_FLAG ]] || readonly -f db::migrations::validate::bootstrap

#--------------------------------------------------
# Function:
#   db::migrations::validate::check_single_migration <database_url> <db_name> <migration_file> <dump_dir>
#
# Description:
#   Validates that a single migration is reversible:
#     a. Dump schema to <dump_dir>/before.sql
#     b. Run migration --up (fail → cleanup → E_MIGRATION_UP)
#     c. Run migration --down (fail → cleanup → E_MIGRATION_DOWN)
#     d. Dump schema to <dump_dir>/after.sql
#     e. Diff before vs after (non-empty → cleanup → E_DIFF_FAILED)
#     f. Remove dump files
#     g. Run migration --up again to advance state for the next iteration
#
# Arguments:
#   <database_url>   Full PostgreSQL connection URL for the temp database
#   <db_name>        The temporary database name
#   <migration_file> Relative path, e.g. migrations/Version19700101000000.php
#   <dump_dir>       Directory for temporary dump files
#
# Returns:
#   0 on success
#   E_MIGRATION_UP when --up fails (including re-apply)
#   E_MIGRATION_DOWN when --down fails
#   E_DIFF_FAILED when the schema before and after differ
#
# Outputs:
#   Writes all progress and error messages to stdout via output.sh
#
# Globals:
#   E_DIFF_FAILED    (read)
#   E_MIGRATION_DOWN (read)
#   E_MIGRATION_UP   (read)
#
# Side Effects:
#   Executes SQL, writes and removes temporary dump files
#
# Example:
#   db::migrations::validate::check_single_migration \
#       'postgresql://admin:pass@db:5432/app_dev_check_migration?serverVersion=18&charset=utf8' \
#       app_dev_check_migration \
#       migrations/Version19700101000000.php \
#       /tmp/check-migrations.XXXX
#--------------------------------------------------
db::migrations::validate::check_single_migration() {
    local database_url
    local db_name
    local diff_output
    local dump_after
    local dump_before
    local dump_dir
    local migration_class
    local migration_file
    local output
    local step_label

    database_url="$1"
    db_name="$2"
    migration_file="$3"
    dump_dir="$4"

    migration_class="$(db::migrations::validate::get_migration_class "${migration_file}")"
    step_label="${migration_file##*/}"
    step_label="${step_label%.php}"
    dump_before="${dump_dir}/before.sql"
    dump_after="${dump_dir}/after.sql"

    output::print_pending "${step_label}"

    if ! output="$(db::migrations::validate::dump_schema "${db_name}" "${dump_before}" 2>&1)"
    then
        output::print_error "${step_label}" \
            'pg_dump failed — check the db container is running' \
            "${output}"
        db::migrations::validate::cleanup "${db_name}" "${dump_before}"

        return "${E_MIGRATION_UP}"
    fi


    if ! output="$(db::migrations::validate::run_migration "${database_url}" --up "${migration_class}" 2>&1)"
    then
        output::print_error "${step_label}" \
            "--up failed for ${migration_class}" \
            "${output}"
        db::migrations::validate::cleanup "${db_name}" "${dump_before}"

        return "${E_MIGRATION_UP}"
    fi

    if ! output="$(db::migrations::validate::run_migration "${database_url}" --down "${migration_class}" 2>&1)"
    then
        output::print_error "${step_label}" \
            "--down failed for ${migration_class}" \
            "${output}"
        db::migrations::validate::cleanup "${db_name}" "${dump_before}"

        return "${E_MIGRATION_DOWN}"
    fi

    if ! output="$(db::migrations::validate::dump_schema "${db_name}" "${dump_after}" 2>&1)"
    then
        output::print_error "${step_label}" \
            'pg_dump (after down) failed — check the db container is running' \
            "${output}"
        db::migrations::validate::cleanup "${db_name}" "${dump_before}" "${dump_after}"

        return "${E_DIFF_FAILED}"
    fi

    if ! diff -u "${dump_before}" "${dump_after}" &> /dev/null
    then
        diff_output="$(diff -u "${dump_before}" "${dump_after}" || true)"
        output::print_error "${step_label}" \
            "schema mismatch after up+down for ${migration_class} — migration is not reversible" \
            "${diff_output}"
        db::migrations::validate::cleanup "${db_name}" "${dump_before}" "${dump_after}"

        return "${E_DIFF_FAILED}"
    fi

    rm -f "${dump_before}" "${dump_after}"

    # the fourth parameter is for test only as we cannot check the number of times the functions is called in a subshell
    if ! output="$(db::migrations::validate::run_migration "${database_url}" --up "${migration_class}" 'reapply up' 2>&1)"
    then
        output::print_error "${step_label}" \
            "re-applying --up failed for ${migration_class}" \
            "${output}"
        db::migrations::validate::cleanup "${db_name}"

        return "${E_MIGRATION_UP}"
    fi

    output::print_success "${step_label}"
}
[[ -v TEST_FLAG ]] || readonly -f db::migrations::validate::check_single_migration

# ─── Main ────────────────────────────────────────────────────────────────────

#--------------------------------------------------
# Function:
#   db::migrations::validate
#
# Description:
#   Entry point. Validates reversibility for every migration present in HEAD
#   but not in GIT_TARGET_BRANCH. When no migrations need checking, exits
#   immediately with a success message. Otherwise creates a temporary database,
#   bootstraps roles, runs baseline migrations, then for each new migration:
#   dumps schema, runs up, runs down, compares dumps. Cleans up on exit.
#
# Arguments:
#   N/A
#
# Returns:
#   0 when all migrations are reversible or nothing needs checking
#   E_CONFIG_ERROR on configuration or git state problems
#   E_MIGRATION_PREPARE when database bootstrap fails
#   E_MIGRATION_UP when a migration --up fails
#   E_MIGRATION_DOWN when a migration --down fails
#   E_DIFF_FAILED when schema before and after an up+down cycle differ
#
# Outputs:
#   Writes progress and result messages to stdout via output.sh
#
# Globals:
#   E_CONFIG_ERROR (read)
#   PROJECT_ROOT   (read)
#
# Side Effects:
#   Creates and drops a temporary PostgreSQL database
#
# Example:
#   db::migrations::validate
#--------------------------------------------------
db::migrations::validate() {
    local -i exit_status
    local current_branch
    local custom_db_name
    local database_url
    local db_name
    local dump_dir
    local migration_file
    local -a new_migrations
    local target_branch

    trap output::cleanup EXIT
    trap 'exit 130' SIGINT
    trap 'exit 143' SIGTERM

    current_branch="$(git -C "${PROJECT_ROOT}" rev-parse --abbrev-ref HEAD)"

    if [[ "${current_branch}" == 'main' ]]
    then
        output::print_success 'nothing to check (current branch is main)'

        return 0
    fi

    target_branch="$(db::migrations::validate::read_git_target_branch)"
    target_branch="$(db::migrations::validate::resolve_ref "${target_branch}")"

    if [[ "${current_branch}" == "${target_branch}" ]]
    then
        output::print_error 'checking branch configuration' \
            "current branch (${current_branch}) is the same as GIT_TARGET_BRANCH — set GIT_TARGET_BRANCH to a different branch in .env.local"

        return "${E_CONFIG_ERROR}"
    fi

    if ! git -C "${PROJECT_ROOT}" merge-base --is-ancestor "${target_branch}" HEAD 2>/dev/null
    then
        output::print_error 'checking branch ancestry' \
            "${target_branch} is not an ancestor of current branch (${current_branch}) — rebase or merge ${target_branch} into your branch first"

        return "${E_CONFIG_ERROR}"
    fi

    mapfile -t new_migrations < <(db::migrations::validate::list_new_migrations "${target_branch}" || true)

    if [[ "${#new_migrations[@]}" -eq 0 ]]
    then
        output::print_success 'nothing to check (no new migrations on this branch)'

        return 0
    fi

    if ! db_name="$(docker::db::resolve_db_name dev 2>&1)"
    then
        output::print_error 'resolving database name' \
            'check that DB_NAME is set in ops/docker/.env or ops/docker/.env.local'

        return "${E_CONFIG_ERROR}"
    fi
    custom_db_name="${db_name}_check_migration"
    database_url="$(db::migrations::validate::build_database_url "${custom_db_name}")" || return $?

    output::print_stage '🗄️' 'Bootstrapping database'

    db::migrations::validate::bootstrap "${custom_db_name}" \
        "${database_url}" "${target_branch}" || return $?

    dump_dir="$(mktemp -d -t check-migrations.XXXXXXXXXX)"

    output::print_stage '🔍' 'Checking migrations'

    for migration_file in "${new_migrations[@]}"
    do
        exit_status=0
        db::migrations::validate::check_single_migration "${database_url}" \
            "${custom_db_name}" "${migration_file}" "${dump_dir}" \
            || exit_status=$?

        if [[ "${exit_status}" -ne 0 ]]
        then
            rmdir "${dump_dir}" 2>/dev/null || true

            return "${exit_status}"
        fi
    done

    rmdir "${dump_dir}" 2>/dev/null || true

    db::migrations::validate::drop_database "${custom_db_name}"
}
[[ -v TEST_FLAG ]] || readonly -f db::migrations::validate

# ─── Constants / globals ──────────────────────────────────────────────────────

if [[ -z "${PROJECT_ROOT:-}" ]]
then
    PROJECT_ROOT=
    PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

    [[ -v TEST_FLAG ]] || readonly PROJECT_ROOT
fi

# ─── Imports ──────────────────────────────────────────────────────────────────

# shellcheck source=output.sh
source "${PROJECT_ROOT}/dev-tools/lib/output.sh"
# shellcheck source=db-create.sh
source "${PROJECT_ROOT}/dev-tools/lib/db-create.sh"
# shellcheck source=db-roles-setup.sh
source "${PROJECT_ROOT}/dev-tools/lib/db-roles-setup.sh"
# shellcheck source=docker.sh
source "${PROJECT_ROOT}/dev-tools/lib/docker.sh"
# shellcheck source=exit-codes.sh
source "${PROJECT_ROOT}/dev-tools/lib/exit-codes.sh"

