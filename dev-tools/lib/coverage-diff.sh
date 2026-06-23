#!/usr/bin/env bash
set -euo pipefail

# ─── Guard ────────────────────────────────────────────────────────────────────

[[ "$( type -t coverage::diff::read_git_target_branch || true )" != 'function' ]] || return 0

# ─── Functions ────────────────────────────────────────────────────────────────

#--------------------------------------------------
# Function:
#   coverage::diff::read_git_target_branch
#
# Description:
#   Returns the value of GIT_TARGET_BRANCH from the root .env / .env.local
#   files. .env.local overrides .env. Defaults to 'main' when the variable
#   is absent from both files.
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
#   branch="$(coverage::diff::read_git_target_branch)"
#--------------------------------------------------
coverage::diff::read_git_target_branch() {
    local branch

    branch="$(
        set -a
        set +u
        # shellcheck source=/dev/null
        [[ ! -f "${PROJECT_ROOT}/.env" ]] || source "${PROJECT_ROOT}/.env"
        # shellcheck source=/dev/null
        [[ ! -f "${PROJECT_ROOT}/.env.local" ]] || source "${PROJECT_ROOT}/.env.local"
        set -u
        set +a

        printf '%s' "${GIT_TARGET_BRANCH:-}"
    )"

    if [[ -z "${branch}" ]]
    then
        branch='main'
    fi

    printf '%s' "${branch}"
}
[[ -v TEST_FLAG ]] || readonly -f coverage::diff::read_git_target_branch

#--------------------------------------------------
# Function:
#   coverage::diff::resolve_compare_branch <name>
#
# Description:
#   Determines the git ref to pass as --compare-branch to diff-cover.
#   If <name> already contains a '/', checks the literal value and falls
#   back to HEAD~1 with a warning. Otherwise tries origin/<name> first,
#   then <name> (local), then HEAD~1 with a warning.
#
# Arguments:
#   <name>  Branch name, e.g. 'main' or 'origin/main'
#
# Returns:
#   0 always
#
# Outputs:
#   Prints the resolved ref to stdout
#   Prints a warning to stderr when falling back to HEAD~1
#
# Globals:
#   PROJECT_ROOT (read)
#
# Side Effects:
#   N/A
#
# Example:
#   ref="$(coverage::diff::resolve_compare_branch main)"
#--------------------------------------------------
coverage::diff::resolve_compare_branch() {
    local name

    name="$1"

    if [[ "${name}" == */* ]]
    then
        if git -C "${PROJECT_ROOT}" rev-parse --verify "${name}" >/dev/null 2>&1
        then
            printf '%s' "${name}"

            return 0
        fi

        printf 'coverage-diff: warning: %s does not exist; comparing against HEAD~1\n' "${name}" >&2
    else
        if git -C "${PROJECT_ROOT}" rev-parse --verify "origin/${name}" >/dev/null 2>&1
        then
            printf '%s' "origin/${name}"

            return 0
        fi

        if git -C "${PROJECT_ROOT}" rev-parse --verify "${name}" >/dev/null 2>&1
        then
            printf '%s' "${name}"

            return 0
        fi

        printf 'coverage-diff: warning: neither origin/%s nor %s exists; comparing against HEAD~1\n' "${name}" "${name}" >&2
    fi

    printf '%s' 'HEAD~1'
}
[[ -v TEST_FLAG ]] || readonly -f coverage::diff::resolve_compare_branch

#--------------------------------------------------
# Function:
#   coverage::diff::normalize_report
#
# Description:
#   Rewrites the coverage report so diff-cover can match its file paths
#   against git diff paths. PHPUnit generates absolute paths in <source>
#   (e.g. /app/src) tied to the app container, while diff-cover resolves
#   paths relative to the git root (/work). Replacing the absolute source
#   path with its basename (e.g. src) makes the cobertura lookup key
#   src/Foo/Bar.php match the git diff path src/Foo/Bar.php.
#   Writes the result to COVERAGE_DIFF_NORMALIZED_REPORT.
#
# Arguments:
#   N/A
#
# Returns:
#   0 always
#
# Outputs:
#   N/A
#
# Globals:
#   COVERAGE_DIFF_NORMALIZED_REPORT (read)
#   COVERAGE_DIFF_REPORT            (read)
#   PROJECT_ROOT                    (read)
#
# Side Effects:
#   Writes COVERAGE_DIFF_NORMALIZED_REPORT under PROJECT_ROOT
#
# Example:
#   coverage::diff::normalize_report
#--------------------------------------------------
coverage::diff::normalize_report() {
    sed 's|<source>/[^<]*/\([^/<]*\)</source>|<source>\1</source>|g' \
        "${PROJECT_ROOT}/${COVERAGE_DIFF_REPORT}" \
        > "${PROJECT_ROOT}/${COVERAGE_DIFF_NORMALIZED_REPORT}"
}
[[ -v TEST_FLAG ]] || readonly -f coverage::diff::normalize_report

#--------------------------------------------------
# Function:
#   coverage::diff::has_diff_cover
#
# Description:
#   Returns 0 when the diff-cover binary is available in PATH, 1 otherwise.
#   Used to decide whether to run diff-cover directly (already inside the
#   dev-tools container) or via docker.
#
# Arguments:
#   N/A
#
# Returns:
#   0 when diff-cover is found in PATH
#   1 when diff-cover is not found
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
#   coverage::diff::has_diff_cover && echo "running locally"
#--------------------------------------------------
coverage::diff::has_diff_cover() {
    command -v diff-cover &>/dev/null
}
[[ -v TEST_FLAG ]] || readonly -f coverage::diff::has_diff_cover

#--------------------------------------------------
# Function:
#   coverage::diff::run
#
# Description:
#   Reads the target branch from .env, resolves the compare-branch ref,
#   normalizes the coverage report for path compatibility, then runs
#   diff-cover against the normalized report. When diff-cover is available
#   in PATH (i.e. already inside the dev-tools container) it is called
#   directly; otherwise it is invoked via the dev-tools Docker image.
#   Returns diff-cover's exit status unchanged.
#
# Arguments:
#   N/A
#
# Returns:
#   0 on success
#   non-zero when diff-cover or docker fails
#
# Outputs:
#   Forwards diff-cover output to stdout and stderr
#
# Globals:
#   COVERAGE_DIFF_FAIL_UNDER        (read)
#   COVERAGE_DIFF_NORMALIZED_REPORT (read)
#   PROJECT_ROOT                    (read)
#
# Side Effects:
#   Writes COVERAGE_DIFF_NORMALIZED_REPORT (via coverage::diff::normalize_report)
#   May build the dev-tools Docker image when running from the host
#
# Example:
#   coverage::diff::run
#--------------------------------------------------
coverage::diff::run() {
    local branch
    local compare_branch
    local -a run_args

    branch="$(coverage::diff::read_git_target_branch)"
    compare_branch="$(coverage::diff::resolve_compare_branch "${branch}")"
    coverage::diff::normalize_report

    if coverage::diff::has_diff_cover
    then
        diff-cover "${COVERAGE_DIFF_NORMALIZED_REPORT}" \
            --compare-branch="${compare_branch}" \
            --include-untracked \
            --total-percent-float \
            --fail-under="${COVERAGE_DIFF_FAIL_UNDER}"
    else
        docker::dev_tools::fill_run_args run_args
        docker "${run_args[@]}" diff-cover "${COVERAGE_DIFF_NORMALIZED_REPORT}" \
            --compare-branch="${compare_branch}" \
            --include-untracked \
            --total-percent-float \
            --fail-under="${COVERAGE_DIFF_FAIL_UNDER}"
    fi
}
[[ -v TEST_FLAG ]] || readonly -f coverage::diff::run

# ─── Constants / globals ──────────────────────────────────────────────────────

readonly COVERAGE_DIFF_FAIL_UNDER=100
readonly COVERAGE_DIFF_NORMALIZED_REPORT='var/coverage/php/cobertura.diff.xml'
readonly COVERAGE_DIFF_REPORT='var/coverage/php/cobertura.xml'

if [[ -z "${PROJECT_ROOT:-}" ]]
then
    PROJECT_ROOT=
    PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

    [[ -v TEST_FLAG ]] || readonly PROJECT_ROOT
fi

# ─── Imports ──────────────────────────────────────────────────────────────────

# shellcheck source=dev-tools/lib/docker.sh
source "$(dirname "${BASH_SOURCE[0]}")/docker.sh"
