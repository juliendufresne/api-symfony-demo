Describe 'dev-tools/lib/cert-generate.sh'
    TEST_FLAG=true
    Include lib/cert-generate.sh

    # ==========================================================================
    # cert::generate::check_requirements
    # ==========================================================================
    Describe 'cert::generate::check_requirements'

        It 'returns 1 if mkcert is not installed'
            cat() { /usr/bin/cat "$@"; }

            wrapper::cert::generate::check_requirements() {
                local -i exit_status
                local real_path

                real_path="${PATH}"
                # Isolate PATH so real system binaries are not found.
                PATH="/no-such-path-$$"

                cert::generate::check_requirements
                exit_status=$?

                PATH="${real_path}"

                return "${exit_status}"
            }

            When call wrapper::cert::generate::check_requirements
            The status should equal 1
            The stdout should be blank
            The stderr should include 'mkcert is not installed'
        End

        It 'does nothing when mkcert is installed'
            mkcert() { :; }

            When call cert::generate::check_requirements
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

    End

    # ==========================================================================
    # cert::generate::load_domain
    # ==========================================================================
    Describe 'cert::generate::load_domain'

        wrapper::cert::generate::load_domain() {
            local -i exit_status
            local real_project_root
            local tmp_dir

            real_project_root="${PROJECT_ROOT:-}"
            tmp_dir="$(mktemp -d -t shellcheck-cert.XXXXXXXXXX)"
            PROJECT_ROOT="${tmp_dir}"

            "$@"  # optional setup callback

            cert::generate::load_domain
            exit_status=$?

            PROJECT_ROOT="${real_project_root}"
            rm -r "${tmp_dir}"

            return "${exit_status}"
        }

        noop() { :; }

        write_env() {
            mkdir -p "${PROJECT_ROOT}/ops/docker"
            printf 'DOMAIN=%s\n' "$1" > "${PROJECT_ROOT}/ops/docker/.env"
        }

        write_env_local() {
            mkdir -p "${PROJECT_ROOT}/ops/docker"
            printf 'DOMAIN=%s\n' "$1" > "${PROJECT_ROOT}/ops/docker/.env.local"
        }

        It 'shows a message if DOMAIN is not in a ops/docker/.env file'
            When call wrapper::cert::generate::load_domain noop
            The status should equal 1
            The stdout should be blank
            The stderr should include 'DOMAIN is not set'
        End

        It 'uses DOMAIN from ops/docker/.env when ops/docker/.env.local does not exist'
            When call wrapper::cert::generate::load_domain write_env env.localhost
            The status should be success
            The stdout should equal 'env.localhost'
            The stderr should be blank
        End

        It 'prefers ops/docker/.env.local over ops/docker/.env'
            setup() {
                write_env env.localhost
                write_env_local env-local.localhost
            }

            When call wrapper::cert::generate::load_domain setup
            The status should be success
            The stdout should equal 'env-local.localhost'
            The stderr should be blank
        End

    End

#    # ==========================================================================
#    # cert::generate::one
#    # ==========================================================================
#    Describe 'cert::generate::one'
#
#        It 'outputs Certificate generated when everything goes right'
#            When call wrapper::cert::generate::one
#            The status should be success
#            The stdout should equal 'Certificate generated for app.localhost'
#            The stderr should be blank
#        End
#
#    End

    # ==========================================================================
    # cert::generate
    # ==========================================================================
    Describe 'cert::generate'

        # do not create .local/share files
        mkcert() { :; }
        cert::generate::check_requirements() { :; }
        cert::generate::load_domain() { printf 'app.localhost'; }

        wrapper::cert::generate() {
            local -i exit_status
            local real_home
            local tmp_dir

            tmp_dir="$(mktemp -d -t shellcheck-cert-generate.XXXXXXXXXX)"
            real_home="${HOME}"
            HOME="${tmp_dir}"

            if [[ $# -eq 0 ]]
            then
                cert::generate
                exit_status=$?
            else
                cert::generate "$@"
                exit_status=$?
            fi

            find "${tmp_dir}" -type f
            HOME="${real_home}"

            rm -r "${tmp_dir}"

            return "${exit_status}"
        }

        It 'generates app.localhost and db.app.localhost certs when no arguments provided'
            When call wrapper::cert::generate
            The status should be success
            The stdout should include '.local/share/local-dev/config/app.localhost.yml'
            The stdout should include '.local/share/local-dev/config/db.app.localhost.yml'
            The stderr should be blank
        End

        It 'generates cert for one domain when specified'
            When call wrapper::cert::generate 'custom-app.localhost'
            The status should be success
            The stdout should include '.local/share/local-dev/config/custom-app.localhost.yml'
            The stdout should not include '.local/share/local-dev/config/db.custom-app.localhost.yml'
            The stderr should be blank
        End

        It 'fails when requirements are not met'
            cert::generate::check_requirements() { return 2; }

            When call cert::generate
            The status should equal 2
            The stdout should be blank
            The stderr should be blank
        End

        It 'does not check requirements twice'
            CERT_REQUIREMENTS_CHECKED=true
            cert::generate::check_requirements() { printf 'cert::generate::check_requirements called'; }

            When call wrapper::cert::generate
            The status should be success
            The stdout should not include 'cert::generate::check_requirements called'
            The stderr should be blank
        End

        It 'fails when domain fails to load'
            cert::generate::load_domain() { printf 'error from stderr should be shown' >&2; return 2; }

            When call cert::generate
            The status should equal 2
            The stdout should be blank
            The stderr should equal 'error from stderr should be shown'
        End

    End

End
