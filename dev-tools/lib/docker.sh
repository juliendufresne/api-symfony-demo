#!/usr/bin/env bash
set -euo pipefail

# ─── Guard ────────────────────────────────────────────────────────────────────

[[ "$( type -t docker::is_installed || true )" != 'function' ]] || return 0

# ─── Functions ────────────────────────────────────────────────────────────────

#--------------------------------------------------
# Function:
#   docker::is_installed
#
# Description:
#   Verify that the Docker binary is installed and accessible in PATH.
#
# Arguments:
#   N/A
#
# Returns:
#   0 when Docker is installed
#   1 when Docker is not installed
#
# Outputs:
#   N/A
#
# Globals:
#   N/A
#
# Side Effects:
#   N/A
#
# Example:
#   docker::is_installed
#--------------------------------------------------
docker::is_installed() {
    command -v docker &> /dev/null
}
[[ -v TEST_FLAG ]] || readonly -f docker::is_installed

#--------------------------------------------------
# Function:
#   docker::is_running
#
# Description:
#   Verify that the Docker daemon is currently running.
#
# Arguments:
#   N/A
#
# Returns:
#   0 when Docker daemon is running
#   1 when Docker daemon is not running
#
# Outputs:
#   N/A
#
# Globals:
#   N/A
#
# Side Effects:
#   N/A
#
# Example:
#   docker::is_running
#--------------------------------------------------
docker::is_running() {
    docker info &> /dev/null
}
[[ -v TEST_FLAG ]] || readonly -f docker::is_running

#--------------------------------------------------
# Function:
#   docker::app::build
#
# Description:
#   Build the project Docker image using docker compose. Loads env files
#   from ops/docker/.env and ops/docker/.env.local.
#
# Arguments:
#   N/A
#
# Returns:
#   0 on success
#   non-zero when the build fails
#
# Outputs:
#   Build output goes to stdout/stderr as usual.
#
# Globals:
#   PROJECT_ROOT (read, optional — defaults to the parent of the scripts
#                directory when not set by the caller)
#
# Side Effects:
#   Builds the Docker image for the project
#
# Example:
#   docker::app::build
#--------------------------------------------------
docker::app::build() {
    local -a compose_args
    local env_file
    local -i exit_status

    pushd "${PROJECT_ROOT}" &>/dev/null
    compose_args=()
    for env_file in .env .env.local
    do
        if [[ -f "ops/docker/${env_file}" ]]
        then
            compose_args+=(--env-file "ops/docker/${env_file}")
        fi
    done

    compose_args+=(-f 'ops/docker/compose.yaml')
    exit_status=0
    DOCKER_BUILDKIT=1 COMPOSE_DOCKER_CLI_BUILD=1 docker compose "${compose_args[@]}" build || exit_status=$?
    popd &>/dev/null

    return "${exit_status}"
}
[[ -v TEST_FLAG ]] || readonly -f docker::app::build

#--------------------------------------------------
# Function:
#   docker::db::resolve_db_name <php_env>
#
# Description:
#   Reads DB_NAME from ops/docker/.env (overridden by ops/docker/.env.local)
#   and appends '_test' when php_env is 'test'. Prints the resolved name.
#
# Arguments:
#   <php_env>  Environment: 'dev' or 'test'
#
# Returns:
#   0 always
#
# Outputs:
#   Prints the resolved database name to stdout
#
# Globals:
#   PROJECT_ROOT (read)
#
# Side Effects:
#   N/A
#
# Example:
#   docker::db::resolve_db_name
#   docker::db::resolve_db_name dev
#   docker::db::resolve_db_name test
#--------------------------------------------------
docker::db::resolve_db_name() {
    local db_name
    local php_env

    php_env="${1:-}"

    db_name="$(
        set -a
        # shellcheck source=/dev/null
        [[ ! -f "${PROJECT_ROOT}/ops/docker/.env" ]] || source "${PROJECT_ROOT}/ops/docker/.env"
        # shellcheck source=/dev/null
        [[ ! -f "${PROJECT_ROOT}/ops/docker/.env.local" ]] || source "${PROJECT_ROOT}/ops/docker/.env.local"
        set +a

        printf '%s' "${DB_NAME:-}"
    )"

    if [[ -z "${db_name}" ]]
    then
        return 1
    fi

    if [[ "${php_env}" == 'test' ]]
    then
        db_name="${db_name}_test"
    fi

    printf '%s' "${db_name}"
}
[[ -v TEST_FLAG ]] || readonly -f docker::db::resolve_db_name

#--------------------------------------------------
# Function:
#   docker::db::resolve_role_name
#
# Description:
#   Reads POSTGRES_USER from ops/docker/.env (overridden by ops/docker/.env.local)
#   and appends '_test' when php_env is 'test'.
#   Prints the resolved name.
#
# Arguments:
#   N/A
#
# Returns:
#   0 always
#
# Outputs:
#   Prints the resolved role name to stdout
#
# Globals:
#   PROJECT_ROOT (read)
#
# Side Effects:
#   N/A
#
# Example:
#   docker::db::resolve_role_name
#--------------------------------------------------
docker::db::resolve_role_name() {
    local role_name

    role_name="$(
        set -a
        # shellcheck source=/dev/null
        [[ ! -f "${PROJECT_ROOT}/ops/docker/.env" ]] || source "${PROJECT_ROOT}/ops/docker/.env"
        # shellcheck source=/dev/null
        [[ ! -f "${PROJECT_ROOT}/ops/docker/.env.local" ]] || source "${PROJECT_ROOT}/ops/docker/.env.local"
        set +a

        printf '%s' "${POSTGRES_USER:-}"
    )"

    printf '%s' "${role_name}"
}
[[ -v TEST_FLAG ]] || readonly -f docker::db::resolve_role_name

#--------------------------------------------------
# Function:
#   docker::db::exec_psql [psql-arg...]
#
# Description:
#   Execute psql inside the running db container via docker compose exec.
#   The query comes either from positional arguments or, when none are
#   given, from stdin (so callers can pipe SQL files); it is an error to
#   provide neither.
#
# Arguments:
#   [psql-arg...]  Any arguments forwarded directly to psql
#
# Returns:
#   Exit status of the psql command
#   1 when no query is provided as argument or on stdin
#
# Outputs:
#   Forwards psql stdout and stderr to the caller
#
# Globals:
#   PROJECT_ROOT (read, optional — defaults to the parent of the scripts
#                directory when not set by the caller)
#
# Side Effects:
#   N/A
#
# Example:
#   docker::db::exec_psql -U postgres postgres -c "SELECT 1"
#   docker::db::exec_psql -U postgres my_db < migration.sql
#--------------------------------------------------
docker::db::exec_psql() {
    local db_name
    local db_role
    local php_env
    local stdin_query
    local -a sql_queries
    local -a sql_vars

    db_name=''
    db_role=''
    php_env=''
    stdin_query=''
    sql_queries=()
    sql_vars=()

    while [[ $# -gt 0 ]]
    do
        case "$1" in
            --db-name)
                if [[ $# -eq 1 ]]
                then
                    printf 'docker::db::exec_psql: error: --db-name requires a value' >&2

                    return 1
                fi

                db_name="$2"
                shift 2
                ;;
            --db-role)
                if [[ $# -eq 1 ]]
                then
                    printf 'docker::db::exec_psql: error: --db-role requires a value' >&2

                    return 1
                fi

                db_role="$2"
                shift 2
                ;;
            --php-env)
                if [[ $# -eq 1 ]]
                then
                    printf 'docker::db::exec_psql: error: --php-env requires a value' >&2

                    return 1
                fi

                php_env="$2"
                shift 2
                ;;
            -v)
                if [[ $# -eq 1 ]]
                then
                    printf 'docker::db::exec_psql: error: -v requires a value' >&2

                    return 1
                fi

                sql_vars+=(-v "$2")
                shift 2
                ;;
            *)
                sql_queries+=("$1")
                shift
                ;;
        esac
    done

    if [[ -z "${db_name}" ]]
    then
        db_name="$(docker::db::resolve_db_name "${php_env}")"
    fi

    if [[ -z "${db_name}" ]]
    then
        printf 'docker::db::exec_psql: error: could not guess db name. Please pass --db-name <name>' >&2

        return 1
    fi

    if [[ -z "${db_role}" ]]
    then
        db_role="$(docker::db::resolve_role_name)"
    fi

    if [[ -z "${db_role}" ]]
    then
        printf 'docker::db::exec_psql: error: could not guess db role. Please pass --db-role <name>' >&2

        return 1
    fi


    if [[ "${#sql_queries[@]}" -gt 0 ]]
    then
        docker compose -f "${PROJECT_ROOT}/ops/docker/compose.yaml" exec -T db psql -U "${db_role}" "${db_name}" "${sql_vars[@]}" -tAc "${sql_queries[@]}"

        return
    fi

    if [[ ! -t 0 ]]
    then
        stdin_query="$(cat)"
    fi

    if [[ -z "${stdin_query}" ]]
    then
        printf 'docker::db::exec_psql: error: missing query to execute' >&2

        return 1
    fi

    printf '%s\n' "${stdin_query}" | docker compose -f "${PROJECT_ROOT}/ops/docker/compose.yaml" exec -T db psql -U "${db_role}" "${db_name}" "${sql_vars[@]}"
}
[[ -v TEST_FLAG ]] || readonly -f docker::db::exec_psql

#--------------------------------------------------
# Function:
#   docker::dev_tools::image_name
#
# Description:
#   Resolve the dev-tools image name.  Precedence (highest first):
#     1. DEV_IMAGE environment variable (already exported by the shell)
#     2. DEV_IMAGE= line in <project>/ops/docker/.env.local
#     3. DEV_IMAGE= line in <project>/ops/docker/.env
#     4. Hard-coded default: dev-tools
#
# Arguments:
#   N/A
#
# Returns:
#   0 Always
#
# Outputs:
#   Prints the image name to stdout
#
# Globals:
#   DEV_IMAGE    (read, optional)
#   PROJECT_ROOT (read, optional — defaults to the parent of the scripts
#                directory when not set by the caller)
#
# Side Effects:
#   N/A
#
# Example:
#   image="$(docker::dev_tools::image_name)"
#--------------------------------------------------
docker::dev_tools::image_name() {
    local dev_image_name

    dev_image_name="${DEV_IMAGE:-}"

    if [[ -z "${dev_image_name}" ]]
    then
        dev_image_name="$(
            set -a
            # shellcheck source=/dev/null
            [[ -f "${PROJECT_ROOT}/ops/docker/.env" ]] && source "${PROJECT_ROOT}/ops/docker/.env"
            # shellcheck source=/dev/null
            [[ -f "${PROJECT_ROOT}/ops/docker/.env.local" ]] && source "${PROJECT_ROOT}/ops/docker/.env.local"
            printf '%s' "${DEV_IMAGE:-dev-tools}"
        )"
    fi

    printf '%s' "${dev_image_name:-dev-tools}"
}
[[ -v TEST_FLAG ]] || readonly -f docker::dev_tools::image_name

#--------------------------------------------------
# Function:
#   docker::dev_tools::ensure <image>
#
# Description:
#   Verify that the dev-tools image exists locally.  If it does not,
#   build it from ops/docker/dev-tools/Dockerfile using the project root
#   as the build context.
#
# Arguments:
#   <image>  The image name/tag to inspect and, if absent, build
#
# Returns:
#   0 when the image exists or was successfully built
#   non-zero when the build fails
#
# Outputs:
#   Writes a 'building...' notice to stderr when a build is triggered;
#   build output goes to stdout/stderr as usual.
#
# Globals:
#   PROJECT_ROOT (read, optional — defaults to the parent of the scripts
#                directory when not set by the caller)
#
# Side Effects:
#   May build a Docker image
#
# Example:
#   docker::dev_tools::ensure "$(docker::dev_tools::image_name)"
#--------------------------------------------------
docker::dev_tools::ensure() {
    local dev_image_name

    dev_image_name="$1"

    docker image inspect "${dev_image_name}" &> /dev/null && return 0

    printf 'Image %s not found — building...\n' "${dev_image_name}" >&2
    DOCKER_BUILDKIT=1 docker build -t "${dev_image_name}" \
        -f "${PROJECT_ROOT}/ops/docker/dev-tools/Dockerfile" \
        "${PROJECT_ROOT}"
}
[[ -v TEST_FLAG ]] || readonly -f docker::dev_tools::ensure

#--------------------------------------------------
# Function:
#   docker::dev_tools::fill_run_args <args-var> [extra-option...]
#
# Description:
#   Resolve the dev-tools image (reading DEV_IMAGE from .env/.env.local
#   when not already in the environment), ensure it is built, then
#   populate a named array with all arguments that go between `docker`
#   and the actual command: `run --rm`, volume mount of the project root
#   at /work, user mapping, optional extra options, and the image name.
#
# Arguments:
#   <args-var>         Name of the caller's array variable to populate
#                      (nameref)
#   [extra-option...]  Zero or more options inserted before the image name
#                      (e.g. -i for stdin piping)
#
# Returns:
#   0 on success
#   non-zero when the image build fails
#
# Outputs:
#   N/A
#
# Globals:
#   PROJECT_ROOT (read, optional — defaults to the parent of the scripts
#                directory when not set by the caller)
#
# Side Effects:
#   May build a Docker image (via docker::dev_tools::ensure)
#
# Example:
#   docker::dev_tools::fill_run_args run_args -i
#--------------------------------------------------
docker::dev_tools::fill_run_args() {
    # name should not match argument so prefixing with "_" to lower the chances
    # shellcheck disable=SC2178
    local -n _dev_tools_run_args_ref="$1"
    local dev_image_name
    local group_id
    local user_id

    shift

    dev_image_name="$(docker::dev_tools::image_name)"
    docker::dev_tools::ensure "${dev_image_name}" || return 1

    user_id="$(id -u)"
    group_id="$(id -g)"
    _dev_tools_run_args_ref=(run --rm -v "${PROJECT_ROOT}:/work" --user "${user_id}:${group_id}")
    if [[ $# -gt 0 ]]
    then
        _dev_tools_run_args_ref+=("$@")
    fi
    _dev_tools_run_args_ref+=("${dev_image_name}")
}
[[ -v TEST_FLAG ]] || readonly -f docker::dev_tools::fill_run_args

#--------------------------------------------------
# Function:
#   docker::dev_tools::build
#
# Description:
#   Build the dev-tools Docker image from ops/docker/dev-tools/Dockerfile.
#
# Arguments:
#   N/A
#
# Returns:
#   0 on success
#   non-zero when the build fails
#
# Outputs:
#   Build output goes to stdout/stderr as usual.
#
# Globals:
#   PROJECT_ROOT (read, optional — defaults to the parent of the scripts
#                directory when not set by the caller)
#
# Side Effects:
#   Builds the dev-tools Docker image
#
# Example:
#   docker::dev_tools::build
#--------------------------------------------------
docker::dev_tools::build() {
    local dev_image_name
    local -i exit_status

    pushd "${PROJECT_ROOT}" &>/dev/null

    dev_image_name="$(docker::dev_tools::image_name)"
    exit_status=0
    DOCKER_BUILDKIT=1 docker build -t "${dev_image_name}" -f ops/docker/dev-tools/Dockerfile . || exit_status=$?

    popd &>/dev/null

    return "${exit_status}"
}
[[ -v TEST_FLAG ]] || readonly -f docker::dev_tools::build

#--------------------------------------------------
# Function:
#   docker::dev_tools::run_commitlint
#
# Description:
#   Read a commit message from stdin and run commitlint inside the
#   dev-tools container.
#
# Arguments:
#   N/A
#
# Returns:
#   0 when the commit message passes commitlint
#   non-zero when the commit message has violations or the container fails
#
# Outputs:
#   Writes commitlint output to stdout
#
# Globals:
#   PROJECT_ROOT (read, optional — defaults to the parent of the scripts
#                directory when not set by the caller)
#
# Side Effects:
#   May build the dev-tools image (via docker::dev_tools::fill_run_args)
#
# Example:
#   sed '/^#/d' "${commit_msg_file}" | docker::dev_tools::run_commitlint
#--------------------------------------------------
docker::dev_tools::run_commitlint() {
    local -a run_args

    docker::dev_tools::fill_run_args run_args -i
    docker "${run_args[@]}" commitlint --config dev-tools/commitlint.config.cjs
}
[[ -v TEST_FLAG ]] || readonly -f docker::dev_tools::run_commitlint

#--------------------------------------------------
# Function:
#   docker::traefik::running_id
#
# Description:
#   Print the container ID of the running Traefik container, or nothing
#   when Traefik is not running.
#
# Arguments:
#   N/A
#
# Returns:
#   0 when docker ps succeeds (even if no container is running)
#   non-zero when the docker ps command itself fails
#
# Outputs:
#   Prints the container ID to stdout, or nothing when not running
#
# Globals:
#   N/A
#
# Side Effects:
#   N/A
#
# Example:
#   id="$(docker::traefik::running_id)"
#--------------------------------------------------
docker::traefik::running_id() {
    docker ps --filter name=^traefik$ --filter status=running -q
}
[[ -v TEST_FLAG ]] || readonly -f docker::traefik::running_id

#--------------------------------------------------
# Function:
#   docker::traefik::start
#
# Description:
#   Start the Traefik container via docker compose.
#
# Arguments:
#   N/A
#
# Returns:
#   0 on success
#   non-zero when docker compose fails
#
# Outputs:
#   Compose output goes to stdout/stderr as usual.
#
# Globals:
#   PROJECT_ROOT (read, optional — defaults to the parent of the scripts
#                directory when not set by the caller)
#
# Side Effects:
#   Starts the Traefik Docker container
#
# Example:
#   docker::traefik::start
#--------------------------------------------------
docker::traefik::start() {
    local -i exit_status

    pushd "${PROJECT_ROOT}" &>/dev/null
    exit_status=0
    docker compose -f ops/docker/traefik/compose.yaml up -d || exit_status=$?
    popd &>/dev/null

    return "${exit_status}"
}
[[ -v TEST_FLAG ]] || readonly -f docker::traefik::start

# ─── Constants / globals ──────────────────────────────────────────────────────

if [[ -z "${PROJECT_ROOT:-}" ]]
then
    PROJECT_ROOT=
    PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

    [[ -v TEST_FLAG ]] || readonly PROJECT_ROOT
fi
