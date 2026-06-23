#!/usr/bin/env bash
set -euo pipefail

# ─── Guard ────────────────────────────────────────────────────────────────────

[[ "$( type -t cert::generate::check_requirements || true )" != 'function' ]] || return 0

# ─── Functions ────────────────────────────────────────────────────────────────

#--------------------------------------------------
# Function:
#   cert::generate::check_requirements
#
# Description:
#   Verify that mkcert is installed.
#
# Arguments:
#   N/A
#
# Returns:
#   0 when all requirements are met
#   1 when mkcert is not installed
#
# Outputs:
#   Writes an error message to stderr on failure
#
# Globals:
#   BOLD   (read)
#   RESET  (read)
#   YELLOW (read)
#
# Side Effects:
#   N/A
#
# Example:
#   cert::generate::check_requirements
#--------------------------------------------------
cert::generate::check_requirements() {
    if ! command -v mkcert > /dev/null 2>&1
    then
        cat >&2 << EOF

  ${YELLOW}${BOLD}⚠  mkcert is not installed.${RESET}

  mkcert is required to generate local TLS certificates.
  Install: https://github.com/FiloSottile/mkcert#installation

EOF

        return 1
    fi
}
[[ -v TEST_FLAG ]] || readonly -f cert::generate::check_requirements

#--------------------------------------------------
# Function:
#   cert::generate::load_domain
#
# Description:
#   Source ops/docker/.env and ops/docker/.env.local in a subshell to read DOMAIN,
#   then verify it is set and write it to stdout.
#
# Arguments:
#   N/A
#
# Returns:
#   0 when DOMAIN is set
#   1 when DOMAIN is empty after sourcing the env files
#
# Outputs:
#   Writes the domain to stdout on success
#   Writes an error message to stderr when DOMAIN is unset
#
# Globals:
#   BOLD         (read)
#   PROJECT_ROOT (read)
#   RESET        (read)
#   YELLOW       (read)
#
# Side Effects:
#   N/A
#
# Example:
#   cert::generate::load_domain
#--------------------------------------------------
cert::generate::load_domain() {
    local domain

    domain="$(
        set -a
        # shellcheck source=/dev/null
        [[ -f "${PROJECT_ROOT}/ops/docker/.env" ]] && source "${PROJECT_ROOT}/ops/docker/.env"
        # shellcheck source=/dev/null
        [[ -f "${PROJECT_ROOT}/ops/docker/.env.local" ]] && source "${PROJECT_ROOT}/ops/docker/.env.local"
        printf '%s' "${DOMAIN:-}"
    )"

    if [[ -z "${domain}" ]]
    then
        cat >&2 << EOF

  ${YELLOW}${BOLD}⚠  DOMAIN is not set.${RESET}

  Set DOMAIN in ${PROJECT_ROOT}/ops/docker/.env (shared across contributors) or
  override it in ${PROJECT_ROOT}/ops/docker/.env.local (your machine only),
  then retry.

EOF

        return 1
    fi

    printf '%s' "${domain}"
}
[[ -v TEST_FLAG ]] || readonly -f cert::generate::load_domain

# ─── Main ─────────────────────────────────────────────────────────────────────

#--------------------------------------------------
# Function:
#   cert::generate
#
# Description:
#   Check requirements, load the domain, and generate a TLS certificate.
#
# Arguments:
#   N/A
#
# Returns:
#   0 on success
#   1 on error
#
# Outputs:
#   Writes progress and error messages to stdout/stderr
#
# Globals:
#   N/A
#
# Side Effects:
#   Generates TLS certificate files on disk under ~/.local/share/local-dev/certs/
#   Creates a Traefik config file under ~/.local/share/local-dev/config/
#
# Example:
#   cert::generate
#--------------------------------------------------
cert::generate() {
    local domain

    if [[ "${CERT_REQUIREMENTS_CHECKED}" == false ]]
    then
        cert::generate::check_requirements || return $?
        CERT_REQUIREMENTS_CHECKED=true
    fi

    if [[ -z "${1:-}" ]]
    then
        domain="$(cert::generate::load_domain)" || return $?
        cert::generate "${domain}" || return $?
        cert::generate "db.${domain}"

        return $?
    fi

    domain="$1"

    mkcert -install

    mkdir -p "${HOME}/.local/share/local-dev/certs"
    mkdir -p "${HOME}/.local/share/local-dev/config"

    mkcert -cert-file "${HOME}/.local/share/local-dev/certs/${domain}.pem" \
        -key-file  "${HOME}/.local/share/local-dev/certs/${domain}-key.pem" \
        "${domain}"

    cat > "${HOME}/.local/share/local-dev/config/${domain}.yml" << EOF
tls:
  certificates:
    - certFile: /certs/${domain}.pem
      keyFile: /certs/${domain}-key.pem
EOF

    printf 'Certificate generated for %s\n' "${domain}"
}
[[ -v TEST_FLAG ]] || readonly -f cert::generate

# ─── Constants / globals ──────────────────────────────────────────────────────

if [[ -z "${PROJECT_ROOT:-}" ]]
then
    PROJECT_ROOT=
    PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

    [[ -v TEST_FLAG ]] || readonly PROJECT_ROOT
fi
CERT_REQUIREMENTS_CHECKED=false

# ─── Imports ──────────────────────────────────────────────────────────────────

# shellcheck source=colors.sh
source "${PROJECT_ROOT}/dev-tools/lib/colors.sh"
