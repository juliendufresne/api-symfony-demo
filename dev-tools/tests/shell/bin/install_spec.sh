Describe 'dev-tools/bin/install'
    TEST_FLAG=true
    Include bin/install

    # ==========================================================================
    # install::interrupt
    # ==========================================================================
    Describe 'install::interrupt'

        It 'runs output cleanup with the provided exit status'
            output::cleanup() {
                printf 'output::cleanup %s called\n' "$1"
            }

            When call install::interrupt 130
            The status should equal 130
            The stdout should include 'output::cleanup 130 called'
            The stderr should be blank
        End

        It 'returns the provided SIGTERM exit status'
            output::cleanup() {
                printf 'output::cleanup %s called\n' "$1"
            }

            When call install::interrupt 143
            The status should equal 143
            The stdout should include 'output::cleanup 143 called'
            The stderr should be blank
        End

        It 'clears EXIT, SIGINT and SIGTERM traps before cleanup'
            output::cleanup() {
                printf 'output::cleanup %s called\n' "$1"
                trap -p EXIT
                trap -p SIGINT
                trap -p SIGTERM
            }

            trap 'printf "exit trap still active\n"' EXIT
            trap 'printf "sigint trap still active\n"' SIGINT
            trap 'printf "sigterm trap still active\n"' SIGTERM

            When call install::interrupt 130
            The status should equal 130
            The stdout should include 'output::cleanup 130 called'
            The stdout should not include 'exit trap still active'
            The stdout should not include 'sigint trap still active'
            The stdout should not include 'sigterm trap still active'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::configure::stop_app
    # ==========================================================================
    Describe 'install::configure::stop_app'

        It 'fails when make down fails'
            make() { printf 'down output\n'; printf 'down stderr\n' >&2; return 2; }

            When call install::configure::stop_app
            The status should equal ${E_INSTALL_DOCKER_DOWN}
            The stdout should include 'stopping docker app'
            The stdout should include 'failed to stop docker app'
            The stdout should include 'down output'
            The stdout should include 'down stderr'
            The stderr should be blank
        End

        It 'succeeds when make down succeeds'
            make() { printf 'down output\n'; printf 'down stderr\n' >&2; }

            When call install::configure::stop_app
            The status should be success
            The stdout should include 'stopping docker app'
            The stdout should include 'docker app stopped'
            The stdout should not include 'down output'
            The stdout should not include 'down stderr'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::configure::git_hooks
    # ==========================================================================
    Describe 'install::configure::git_hooks'

        It 'shows that git hooks are already configured when it was previously configured'
            git() { printf 'dev-tools/.githooks'; }

            When call install::configure::git_hooks
            The status should be success
            The stdout should include 'git hooks already configured'
            The stderr should be blank
        End

        It 'shows that git hooks is configured when it was not previously configured'
            git() { printf ''; }

            When call install::configure::git_hooks
            The status should be success
            The stdout should include 'git hooks configured (dev-tools/.githooks)'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::configure::env_local_variable
    # ==========================================================================
    Describe 'install::configure::env_local_variable'

        It 'fails when the variable is missing from ops/docker/.env'
            wrapper::install::configure::env_local_variable() {
                local -i exit_status
                local real_project_root
                local tmp_dir

                tmp_dir="$(mktemp -d -t shellcheck-install.XXXXXXXXXX)"
                real_project_root="${PROJECT_ROOT}"
                PROJECT_ROOT="${tmp_dir}"

                mkdir -p "${tmp_dir}/ops/docker"
                printf 'OTHER_VALUE=example\n' > "${tmp_dir}/ops/docker/.env"

                install::configure::env_local_variable CUSTOM_VALUE 'example'
                exit_status=$?

                if [[ -f "${tmp_dir}/ops/docker/.env.local" ]]
                then
                    cat "${tmp_dir}/ops/docker/.env.local"
                else
                    printf '.env.local does not exist\n'
                fi

                rm -r "${tmp_dir}"
                PROJECT_ROOT="${real_project_root}"

                return "${exit_status}"
            }

            When call wrapper::install::configure::env_local_variable
            The status should equal ${E_INSTALL_CUSTOMIZE_DOCKER_ENV}
            The stdout should include 'configuring CUSTOM_VALUE'
            The stdout should include 'missing CUSTOM_VALUE definition in ops/docker/.env'
            The stdout should include '.env.local does not exist'
            The stderr should be blank
        End

        It 'uses default value without creating .env.local when requested value matches ops/docker/.env'
            wrapper::install::configure::env_local_variable() {
                local -i exit_status
                local real_project_root
                local tmp_dir

                tmp_dir="$(mktemp -d -t shellcheck-install.XXXXXXXXXX)"
                real_project_root="${PROJECT_ROOT}"
                PROJECT_ROOT="${tmp_dir}"

                mkdir -p "${tmp_dir}/ops/docker"
                printf 'CUSTOM_VALUE=example\n' > "${tmp_dir}/ops/docker/.env"

                install::configure::env_local_variable CUSTOM_VALUE 'example'
                exit_status=$?

                if [[ -f "${tmp_dir}/ops/docker/.env.local" ]]
                then
                    printf '.env.local exists\n'
                else
                    printf '.env.local does not exist\n'
                fi

                rm -r "${tmp_dir}"
                PROJECT_ROOT="${real_project_root}"

                return "${exit_status}"
            }

            When call wrapper::install::configure::env_local_variable
            The status should be success
            The stdout should include 'configuring CUSTOM_VALUE'
            The stdout should include 'using default CUSTOM_VALUE (example)'
            The stdout should include '.env.local does not exist'
            The stderr should be blank
        End

        It 'removes the local override when requested value matches ops/docker/.env'
            wrapper::install::configure::env_local_variable() {
                local -i exit_status
                local real_project_root
                local tmp_dir

                tmp_dir="$(mktemp -d -t shellcheck-install.XXXXXXXXXX)"
                real_project_root="${PROJECT_ROOT}"
                PROJECT_ROOT="${tmp_dir}"

                mkdir -p "${tmp_dir}/ops/docker"
                printf 'CUSTOM_VALUE=example\n' > "${tmp_dir}/ops/docker/.env"
                printf 'CUSTOM_VALUE=other\nUNCHANGED_VALUE=kept\n' > "${tmp_dir}/ops/docker/.env.local"

                install::configure::env_local_variable CUSTOM_VALUE 'example'
                exit_status=$?

                cat "${tmp_dir}/ops/docker/.env.local"

                rm -r "${tmp_dir}"
                PROJECT_ROOT="${real_project_root}"

                return "${exit_status}"
            }

            When call wrapper::install::configure::env_local_variable
            The status should be success
            The stdout should include 'configuring CUSTOM_VALUE'
            The stdout should include 'using default CUSTOM_VALUE (example)'
            The stdout should include 'UNCHANGED_VALUE=kept'
            The stdout should not include 'CUSTOM_VALUE=other'
            The stderr should be blank
        End

        It 'removes .env.local when the removed override was the only entry'
            wrapper::install::configure::env_local_variable() {
                local -i exit_status
                local real_project_root
                local tmp_dir

                tmp_dir="$(mktemp -d -t shellcheck-install.XXXXXXXXXX)"
                real_project_root="${PROJECT_ROOT}"
                PROJECT_ROOT="${tmp_dir}"

                mkdir -p "${tmp_dir}/ops/docker"
                printf 'CUSTOM_VALUE=example\n' > "${tmp_dir}/ops/docker/.env"
                printf 'CUSTOM_VALUE=other\n' > "${tmp_dir}/ops/docker/.env.local"

                install::configure::env_local_variable CUSTOM_VALUE 'example'
                exit_status=$?

                if [[ -f "${tmp_dir}/ops/docker/.env.local" ]]
                then
                    printf '.env.local exists\n'
                else
                    printf '.env.local does not exist\n'
                fi

                rm -r "${tmp_dir}"
                PROJECT_ROOT="${real_project_root}"

                return "${exit_status}"
            }

            When call wrapper::install::configure::env_local_variable
            The status should be success
            The stdout should include 'configuring CUSTOM_VALUE'
            The stdout should include 'using default CUSTOM_VALUE (example)'
            The stdout should include '.env.local does not exist'
            The stderr should be blank
        End

        It 'adds a local override when requested value differs from ops/docker/.env and no local override exists'
            wrapper::install::configure::env_local_variable() {
                local -i exit_status
                local real_project_root
                local tmp_dir

                tmp_dir="$(mktemp -d -t shellcheck-install.XXXXXXXXXX)"
                real_project_root="${PROJECT_ROOT}"
                PROJECT_ROOT="${tmp_dir}"

                mkdir -p "${tmp_dir}/ops/docker"
                printf 'CUSTOM_VALUE=example\n' > "${tmp_dir}/ops/docker/.env"

                install::configure::env_local_variable CUSTOM_VALUE 'custom'
                exit_status=$?

                cat "${tmp_dir}/ops/docker/.env.local"

                rm -r "${tmp_dir}"
                PROJECT_ROOT="${real_project_root}"

                return "${exit_status}"
            }

            When call wrapper::install::configure::env_local_variable
            The status should be success
            The stdout should include 'configuring CUSTOM_VALUE'
            The stdout should include 'custom CUSTOM_VALUE custom added to ops/docker/.env.local'
            The stdout should include 'CUSTOM_VALUE=custom'
            The stderr should be blank
        End

        It 'edits a local override when requested value differs from ops/docker/.env and the local override is outdated'
            wrapper::install::configure::env_local_variable() {
                local -i exit_status
                local real_project_root
                local tmp_dir

                tmp_dir="$(mktemp -d -t shellcheck-install.XXXXXXXXXX)"
                real_project_root="${PROJECT_ROOT}"
                PROJECT_ROOT="${tmp_dir}"

                mkdir -p "${tmp_dir}/ops/docker"
                printf 'CUSTOM_VALUE=example\n' > "${tmp_dir}/ops/docker/.env"
                printf 'CUSTOM_VALUE=old\nUNCHANGED_VALUE=kept\n' > "${tmp_dir}/ops/docker/.env.local"

                install::configure::env_local_variable CUSTOM_VALUE 'custom'
                exit_status=$?

                cat "${tmp_dir}/ops/docker/.env.local"

                rm -r "${tmp_dir}"
                PROJECT_ROOT="${real_project_root}"

                return "${exit_status}"
            }

            When call wrapper::install::configure::env_local_variable
            The status should be success
            The stdout should include 'configuring CUSTOM_VALUE'
            The stdout should include 'edited CUSTOM_VALUE to custom in ops/docker/.env.local'
            The stdout should include 'CUSTOM_VALUE=custom'
            The stdout should include 'UNCHANGED_VALUE=kept'
            The stdout should not include 'CUSTOM_VALUE=old'
            The stderr should be blank
        End

        It 'leaves a local override unchanged when it already matches the requested value'
            wrapper::install::configure::env_local_variable() {
                local -i exit_status
                local real_project_root
                local tmp_dir

                tmp_dir="$(mktemp -d -t shellcheck-install.XXXXXXXXXX)"
                real_project_root="${PROJECT_ROOT}"
                PROJECT_ROOT="${tmp_dir}"

                mkdir -p "${tmp_dir}/ops/docker"
                printf 'CUSTOM_VALUE=example\n' > "${tmp_dir}/ops/docker/.env"
                printf 'CUSTOM_VALUE=custom\nUNCHANGED_VALUE=kept\n' > "${tmp_dir}/ops/docker/.env.local"

                install::configure::env_local_variable CUSTOM_VALUE 'custom'
                exit_status=$?

                cat "${tmp_dir}/ops/docker/.env.local"

                rm -r "${tmp_dir}"
                PROJECT_ROOT="${real_project_root}"

                return "${exit_status}"
            }

            When call wrapper::install::configure::env_local_variable
            The status should be success
            The stdout should include 'configuring CUSTOM_VALUE'
            The stdout should include 'CUSTOM_VALUE unchanged (custom) in ops/docker/.env.local'
            The stdout should include 'CUSTOM_VALUE=custom'
            The stdout should include 'UNCHANGED_VALUE=kept'
            The stdout should not include 'added to ops/docker/.env.local'
            The stdout should not include 'edited CUSTOM_VALUE'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::configure::domain
    # ==========================================================================
    Describe 'install::configure::domain'

        It 'fails when domain is malformed'
            When call install::configure::domain 'example.com/api'
            The status should equal 2
            The stdout should include 'editing ops/docker/.env.local file'
            The stdout should include "'example.com/api' is not a valid hostname: use alphanumeric, hyphens, dots only"
            The stderr should be blank
        End

        It 'fails when domain does not end with .localhost'
            When call install::configure::domain 'example.com'
            The status should equal 2
            The stdout should include 'editing ops/docker/.env.local file'
            The stdout should include "'example.com' is not a valid hostname: must end with .localhost"
            The stderr should be blank
        End

        It 'configures DOMAIN and PROJECT_NAME from the provided domain'
            install::configure::env_local_variable() {
                printf 'configure %s=%s\n' "$1" "$2"
            }

            When call install::configure::domain 'another-example.localhost'
            The status should be success
            The stdout should include 'configure DOMAIN=another-example.localhost'
            The stdout should include 'configure PROJECT_NAME=another-example'
            The stderr should be blank
        End

        It 'fails when DOMAIN configuration fails'
            install::configure::env_local_variable() {
                printf 'configure %s=%s\n' "$1" "$2"
                [[ "$1" != 'DOMAIN' ]] || return ${E_INSTALL_CUSTOMIZE_DOCKER_ENV}
            }

            When call install::configure::domain 'another-example.localhost'
            The status should equal ${E_INSTALL_CUSTOMIZE_DOCKER_ENV}
            The stdout should include 'configure DOMAIN=another-example.localhost'
            The stdout should not include 'configure PROJECT_NAME=another-example'
            The stderr should be blank
        End

        It 'fails when PROJECT_NAME configuration fails'
            install::configure::env_local_variable() {
                printf 'configure %s=%s\n' "$1" "$2"
                [[ "$1" != 'PROJECT_NAME' ]] || return ${E_INSTALL_CUSTOMIZE_DOCKER_ENV}
            }

            When call install::configure::domain 'another-example.localhost'
            The status should equal ${E_INSTALL_CUSTOMIZE_DOCKER_ENV}
            The stdout should include 'configure DOMAIN=another-example.localhost'
            The stdout should include 'configure PROJECT_NAME=another-example'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::configure::host_ids
    # ==========================================================================
    Describe 'install::configure::host_ids'

        id() { printf '500\n'; }

        It 'configures HOST_UID and HOST_GID from the current user'
            install::configure::env_local_variable() {
                printf 'configure %s=%s\n' "$1" "$2"
            }

            When call install::configure::host_ids
            The status should be success
            The stdout should include 'configure HOST_UID=500'
            The stdout should include 'configure HOST_GID=500'
            The stderr should be blank
        End

        It 'fails when HOST_UID configuration fails'
            install::configure::env_local_variable() {
                printf 'configure %s=%s\n' "$1" "$2"
                [[ "$1" != 'HOST_UID' ]] || return ${E_INSTALL_CUSTOMIZE_DOCKER_ENV}
            }

            When call install::configure::host_ids
            The status should equal ${E_INSTALL_CUSTOMIZE_DOCKER_ENV}
            The stdout should include 'configure HOST_UID=500'
            The stdout should not include 'configure HOST_GID=500'
            The stderr should be blank
        End

        It 'fails when HOST_GID configuration fails'
            install::configure::env_local_variable() {
                printf 'configure %s=%s\n' "$1" "$2"
                [[ "$1" != 'HOST_GID' ]] || return ${E_INSTALL_CUSTOMIZE_DOCKER_ENV}
            }

            When call install::configure::host_ids
            The status should equal ${E_INSTALL_CUSTOMIZE_DOCKER_ENV}
            The stdout should include 'configure HOST_UID=500'
            The stdout should include 'configure HOST_GID=500'
            The stderr should be blank
        End
    End

    # ==========================================================================
    # install::configure::postgres_port
    # ==========================================================================
    Describe 'install::configure::postgres_port'
        ss() { :; }
        docker() { :; }

        It 'fails when POSTGRES_PORT is missing from ops/docker/.env'
            wrapper::install::configure::postgres_port() {
                local -i exit_status
                local real_project_root
                local tmp_dir

                tmp_dir="$(mktemp -d -t shellcheck-install.XXXXXXXXXX)"
                real_project_root="${PROJECT_ROOT}"
                PROJECT_ROOT="${tmp_dir}"

                mkdir -p "${tmp_dir}/ops/docker"
                printf 'DOMAIN=example.localhost\n' > "${tmp_dir}/ops/docker/.env"

                install::configure::postgres_port
                exit_status=$?

                if [[ -f "${tmp_dir}/ops/docker/.env.local" ]]
                then
                    cat "${tmp_dir}/ops/docker/.env.local"
                else
                    printf '.env.local does not exist\n'
                fi

                rm -r "${tmp_dir}"
                PROJECT_ROOT="${real_project_root}"

                return "${exit_status}"
            }

            When call wrapper::install::configure::postgres_port
            The status should equal ${E_INSTALL_CUSTOMIZE_DOCKER_ENV}
            The stdout should include 'missing POSTGRES_PORT definition in ops/docker/.env'
            The stdout should include '.env.local does not exist'
            The stderr should be blank
        End

        It 'configures the default POSTGRES_PORT when it is available'
            wrapper::install::configure::postgres_port() {
                local -i exit_status
                local real_project_root
                local tmp_dir

                tmp_dir="$(mktemp -d -t shellcheck-install.XXXXXXXXXX)"
                real_project_root="${PROJECT_ROOT}"
                PROJECT_ROOT="${tmp_dir}"

                install::configure::env_local_variable() {
                    printf 'configure %s=%s\n' "$1" "$2"
                }

                mkdir -p "${tmp_dir}/ops/docker"
                printf 'POSTGRES_PORT=5432\n' > "${tmp_dir}/ops/docker/.env"

                install::configure::postgres_port
                exit_status=$?

                rm -r "${tmp_dir}"
                PROJECT_ROOT="${real_project_root}"

                return "${exit_status}"
            }

            When call wrapper::install::configure::postgres_port
            The status should be success
            The stdout should include 'configure POSTGRES_PORT=5432'
            The stderr should be blank
        End

        It 'configures the next available POSTGRES_PORT when the default port is used'
            ss() { printf 'LISTEN 0 4096 127.0.0.1:5432 0.0.0.0:*\n'; }

            wrapper::install::configure::postgres_port() {
                local -i exit_status
                local real_project_root
                local tmp_dir

                tmp_dir="$(mktemp -d -t shellcheck-install.XXXXXXXXXX)"
                real_project_root="${PROJECT_ROOT}"
                PROJECT_ROOT="${tmp_dir}"

                install::configure::env_local_variable() {
                    printf 'configure %s=%s\n' "$1" "$2"
                }

                mkdir -p "${tmp_dir}/ops/docker"
                printf 'POSTGRES_PORT=5432\n' > "${tmp_dir}/ops/docker/.env"

                install::configure::postgres_port
                exit_status=$?

                rm -r "${tmp_dir}"
                PROJECT_ROOT="${real_project_root}"

                return "${exit_status}"
            }

            When call wrapper::install::configure::postgres_port
            The status should be success
            The stdout should include 'configure POSTGRES_PORT=5433'
            The stderr should be blank
        End

        It 'skips ports already published by docker containers'
            docker() {
                [[ "$1" == 'ps' ]] || return 0
                printf '0.0.0.0:5432->5432/tcp\n'
                printf '0.0.0.0:5433->5432/tcp\n'
            }

            wrapper::install::configure::postgres_port() {
                local -i exit_status
                local real_project_root
                local tmp_dir

                tmp_dir="$(mktemp -d -t shellcheck-install.XXXXXXXXXX)"
                real_project_root="${PROJECT_ROOT}"
                PROJECT_ROOT="${tmp_dir}"

                install::configure::env_local_variable() {
                    printf 'configure %s=%s\n' "$1" "$2"
                }

                mkdir -p "${tmp_dir}/ops/docker"
                printf 'POSTGRES_PORT=5432\n' > "${tmp_dir}/ops/docker/.env"

                install::configure::postgres_port
                exit_status=$?

                rm -r "${tmp_dir}"
                PROJECT_ROOT="${real_project_root}"

                return "${exit_status}"
            }

            When call wrapper::install::configure::postgres_port
            The status should be success
            The stdout should include 'configure POSTGRES_PORT=5434'
            The stderr should be blank
        End

        It 'fails when POSTGRES_PORT configuration fails'
            wrapper::install::configure::postgres_port() {
                local -i exit_status
                local real_project_root
                local tmp_dir

                tmp_dir="$(mktemp -d -t shellcheck-install.XXXXXXXXXX)"
                real_project_root="${PROJECT_ROOT}"
                PROJECT_ROOT="${tmp_dir}"

                install::configure::env_local_variable() {
                    printf 'configure %s=%s\n' "$1" "$2"

                    return ${E_INSTALL_CUSTOMIZE_DOCKER_ENV}
                }

                mkdir -p "${tmp_dir}/ops/docker"
                printf 'POSTGRES_PORT=5432\n' > "${tmp_dir}/ops/docker/.env"

                install::configure::postgres_port
                exit_status=$?

                rm -r "${tmp_dir}"
                PROJECT_ROOT="${real_project_root}"

                return "${exit_status}"
            }

            When call wrapper::install::configure::postgres_port
            The status should equal ${E_INSTALL_CUSTOMIZE_DOCKER_ENV}
            The stdout should include 'configure POSTGRES_PORT=5432'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::configure::generate_tls_cert
    # ==========================================================================
    Describe 'install::configure::generate_tls_cert'

        It 'fails when mkcert fails'
            make() { printf 'output 1\n'; printf 'stderr should be in output' >&2; return 2; }

            When call install::configure::generate_tls_cert
            The status should equal ${E_INSTALL_CERT}
            The stdout should include 'TLS certificate generation'
            The stdout should include 'generation failed: see below for more information'
            The stdout should include 'output 1'
            The stdout should include 'stderr should be in output'
            The stderr should be blank
        End

        It 'succeeds when mkcert succeeds'
            make() { printf 'output 1\n'; printf 'stderr should be in output' >&2; }

            When call install::configure::generate_tls_cert
            The status should be success
            The stdout should include 'TLS certificate generated'
            The stdout should not include 'output 1'
            The stdout should not include 'stderr should be in output'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::docker::check_reachability
    # ==========================================================================
    Describe 'install::docker::check_reachability'

        docker::is_installed() { :; }
        docker::is_running() { :; }

        It 'fails when docker is not installed'
            docker::is_installed() { return 1; }

            When call install::docker::check_reachability
            The status should equal ${E_INSTALL_DOCKER_NOT_INSTALLED}
            The stdout should include 'checking docker'
            The stdout should include 'Docker is not installed'
            The stderr should be blank
        End

        It 'fails when docker is not running'
            docker::is_running() { return 1; }

            When call install::docker::check_reachability
            The status should equal ${E_INSTALL_DOCKER_NOT_RUNNING}
            The stdout should include 'checking docker'
            The stdout should include 'Docker is not running'
            The stderr should be blank
        End

        It 'succeeds when docker is installed and running'
            When call install::docker::check_reachability
            The status should be success
            The stdout should include 'docker is installed and running'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::docker::traefik
    # ==========================================================================
    Describe 'install::docker::traefik'

        It 'succeeds without starting a new container when Traefik is already running'
            docker::traefik::running_id() { printf 'abc123\n'; }

            When call install::docker::traefik
            The status should be success
            The stdout should include 'traefik container is running'
            The stderr should be blank
        End

        It 'succeeds when Traefik is not running and compose starts it successfully'
            docker::traefik::running_id() { :; }
            docker::traefik::start() { :; }

            When call install::docker::traefik
            The status should be success
            The stdout should include 'traefik container is running'
            The stderr should be blank
        End

        It 'fails when checking traefik container fails'
            docker::traefik::running_id() { printf 'extra output shown\n' >&2; return 1; }

            When call install::docker::traefik
            The status should equal ${E_INSTALL_TRAEFIK_CHECK}
            The stdout should include 'fail to start traefik container'
            The stdout should include 'check docker is running'
            The stdout should include 'extra output shown'
            The stderr should be blank
        End

        It 'fails when traefik fails to start'
            docker::traefik::running_id() { :; }
            docker::traefik::start() { printf 'extra output shown\n'; return 1; }

            When call install::docker::traefik
            The status should equal ${E_INSTALL_TRAEFIK_START}
            The stdout should include 'fail to start traefik container'
            The stdout should include 'check error output for more details'
            The stdout should include 'extra output shown'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::docker::build_app_image
    # ==========================================================================
    Describe 'install::docker::build_app_image'

        It 'fails when something went wrong during docker compose build'
            docker::app::build() { printf 'output 2\n'; printf 'stderr 2 should be in output' >&2; return 2; }

            When call install::docker::build_app_image
            The status should equal ${E_INSTALL_APP_IMAGE}
            The stdout should include 'building docker images'
            The stdout should include 'failed to build docker image'
            The stdout should include 'output 2'
            The stdout should include 'stderr 2 should be in output'
            The stderr should be blank
        End

        It 'succeeds when docker compose build succeeds'
            docker::app::build() { printf 'output 2\n'; printf 'stderr 2 should be in output' >&2; }

            When call install::docker::build_app_image
            The status should be success
            The stdout should include 'docker images built'
            The stdout should not include 'output 2'
            The stdout should not include 'stderr 2 should be in output'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::docker::build_dev_tools_image
    # ==========================================================================
    Describe 'install::docker::build_dev_tools_image'

        It 'fails when docker build fails'
            docker::dev_tools::build() { printf 'build output\n'; printf 'build stderr\n' >&2; return 2; }

            When call install::docker::build_dev_tools_image
            The status should equal ${E_INSTALL_DEV_TOOLS_IMAGE}
            The stdout should include 'building dev docker image'
            The stdout should include 'failed to build dev docker image'
            The stdout should include 'build output'
            The stdout should include 'build stderr'
            The stderr should be blank
        End

        It 'succeeds when docker build succeeds'
            docker::dev_tools::build() { printf 'build output\n'; printf 'build stderr\n' >&2; }

            When call install::docker::build_dev_tools_image
            The status should be success
            The stdout should include 'dev docker image built'
            The stdout should not include 'build output'
            The stdout should not include 'build stderr'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::app::composer_install
    # ==========================================================================
    Describe 'install::app::composer_install'

        It 'fails when make composer-install fails'
            make() { printf 'composer output\n'; printf 'composer stderr\n' >&2; return 2; }

            When call install::app::composer_install
            The status should equal ${E_INSTALL_COMPOSER}
            The stdout should include 'installing composer packages'
            The stdout should include 'composer install failed'
            The stdout should include 'composer output'
            The stdout should include 'composer stderr'
            The stderr should be blank
        End

        It 'succeeds when make composer-install succeeds'
            make() { printf 'composer output\n'; printf 'composer stderr\n' >&2; }

            When call install::app::composer_install
            The status should be success
            The stdout should include 'composer packages installed'
            The stdout should not include 'composer output'
            The stdout should not include 'composer stderr'
            The stderr should be blank
        End

        It 'passes composer-install target to make'
            make() { printf '%s\n' "$@"; return 1; }

            When call install::app::composer_install
            The status should equal ${E_INSTALL_COMPOSER}
            The stdout should include 'composer-install'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::app::fix_code_before_start
    # ==========================================================================
    Describe 'install::app::fix_code_before_start'

        make() { :; }

        It 'does nothing when FIX_CODE is not set'
            When call install::app::fix_code_before_start
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'does nothing when FIX_CODE is 0'
            FIX_CODE=0
            When call install::app::fix_code_before_start
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'runs make fix-prettier when FIX_CODE is 1'
            FIX_CODE=1
            PROJECT_ROOT='/some/project'
            When call install::app::fix_code_before_start
            The status should be success
            The stdout should include 'generated code linted'
            The stderr should be blank
        End

        It 'does not fail if make returns a non-zero exit status'
            make() { return 5; }

            FIX_CODE=1
            PROJECT_ROOT='/some/project'
            When call install::app::fix_code_before_start
            The status should be success
            The stdout should include 'generated code linted'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::app::generate_jwt_keys
    # ==========================================================================
    Describe 'install::app::generate_jwt_keys'

        It 'skips generation when private.pem already exists'
            PROJECT_ROOT="$(mktemp -d)"
            mkdir -p "${PROJECT_ROOT}/config/jwt"
            touch "${PROJECT_ROOT}/config/jwt/private.pem"

            When call install::app::generate_jwt_keys
            The status should be success
            The stdout should include 'JWT key pair already exists'
            The stdout should not include 'generating'
            The stderr should be blank
        End

        It 'fails when make jwt-keys fails'
            PROJECT_ROOT="$(mktemp -d)"
            make() { return 1; }

            When call install::app::generate_jwt_keys
            The status should equal ${E_INSTALL_JWT_KEYS}
            The stdout should include 'generating JWT key pair'
            The stdout should include 'failed to generate JWT key pair'
            The stderr should be blank
        End

        It 'succeeds when make jwt-keys succeeds'
            PROJECT_ROOT="$(mktemp -d)"
            make() { :; }

            When call install::app::generate_jwt_keys
            The status should be success
            The stdout should include 'generating JWT key pair'
            The stdout should include 'JWT key pair generated'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::app::launch
    # ==========================================================================
    Describe 'install::app::launch'

        It 'fails when make up fails'
            make() { printf 'output 3\n'; printf 'stderr 3 should be in output' >&2; return 2; }

            When call install::app::launch
            The status should equal ${E_INSTALL_LAUNCH}
            The stdout should include 'starting docker app'
            The stdout should include 'failed to start docker app'
            The stdout should include 'output 3'
            The stdout should include 'stderr 3 should be in output'
            The stderr should be blank
        End

        It 'succeeds when make up succeeds'
            make() { printf 'output 3\n'; printf 'stderr 3 should be in output' >&2; }

            When call install::app::launch
            The status should be success
            The stdout should include 'docker app started'
            The stdout should not include 'output 3'
            The stdout should not include 'stderr 3 should be in output'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::database::create
    # ==========================================================================
    Describe 'install::database::create'

        db::create() { :; }

        It 'fails when db-create script fails'
            db::create() { printf 'make output\n'; printf 'make stderr\n' >&2; return 2; }

            When call install::database::create dev
            The status should equal ${E_INSTALL_DB_CREATE}
            The stdout should include 'creating database'
            The stdout should include 'failed to create database'
            The stdout should include 'make output'
            The stdout should include 'make stderr'
            The stderr should be blank
        End

        It 'shows "failed to check database existence" when db-create script exits 3'
            db::create() { return 3; }

            When call install::database::create dev
            The status should equal ${E_INSTALL_DB_CHECK}
            The stdout should include 'failed to check database existence'
            The stderr should be blank
        End

        It 'shows "database already exists" when db-create script exits 4'
            db::create() { return 4; }

            When call install::database::create dev
            The status should be success
            The stdout should include 'database already exists'
            The stdout should not include 'database created'
            The stderr should be blank
        End

        It 'succeeds without a label when db-create script exits 0'
            When call install::database::create dev
            The status should be success
            The stdout should include 'database created'
            The stdout should not include 'for test'
            The stderr should be blank
        End

        It 'succeeds with a label appended to messages'
            When call install::database::create test ' for test'
            The status should be success
            The stdout should include 'database created for test'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::database::bootstrap_roles
    # ==========================================================================
    Describe 'install::database::bootstrap_roles'

        make() { :; }

        It 'fails when make db-roles-setup fails'
            make() { printf 'make output\n'; printf 'make stderr\n' >&2; return 2; }

            When call install::database::bootstrap_roles dev
            The status should equal ${E_INSTALL_DB_ROLES}
            The stdout should include 'bootstrapping database roles'
            The stdout should include 'failed to bootstrap database roles'
            The stdout should include 'make output'
            The stdout should include 'make stderr'
            The stderr should be blank
        End

        It 'succeeds without a label'
            When call install::database::bootstrap_roles dev
            The status should be success
            The stdout should include 'database roles and schema bootstrapped'
            The stdout should not include 'for test'
            The stderr should be blank
        End

        It 'succeeds with a label appended to messages'
            When call install::database::bootstrap_roles test ' for test'
            The status should be success
            The stdout should include 'database roles and schema bootstrapped for test'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::database::migrate
    # ==========================================================================
    Describe 'install::database::migrate'

        It 'fails when make db-migrate fails'
            make() { printf 'make output\n'; printf 'make stderr\n' >&2; return 2; }

            When call install::database::migrate dev
            The status should equal ${E_INSTALL_DB_MIGRATE}
            The stdout should include 'running database migrations'
            The stdout should include 'failed to run database migrations'
            The stdout should include 'make output'
            The stdout should include 'make stderr'
            The stderr should be blank
        End

        It 'succeeds without a label'
            make() { printf 'make output\n'; printf 'make stderr\n' >&2; }

            When call install::database::migrate dev
            The status should be success
            The stdout should include 'database migrations applied'
            The stdout should not include 'for test'
            The stdout should not include 'make output'
            The stdout should not include 'make stderr'
            The stderr should be blank
        End

        It 'succeeds with a label appended to messages'
            make() { :; }

            When call install::database::migrate test ' for test'
            The status should be success
            The stdout should include 'database migrations applied for test'
            The stderr should be blank
        End

        It 'passes php_env argument to make'
            make() { printf '%s\n' "${*}"; return 1; }

            When call install::database::migrate test ' for test'
            The status should equal ${E_INSTALL_DB_MIGRATE}
            The stdout should include 'php_env=test'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::database::load_fixtures
    # ==========================================================================
    Describe 'install::database::load_fixtures'

        It 'fails when make db-fixtures fails'
            make() { printf 'fixtures output\n'; printf 'fixtures stderr\n' >&2; return 2; }

            When call install::database::load_fixtures dev
            The status should equal ${E_INSTALL_DB_FIXTURES}
            The stdout should include 'loading database fixtures'
            The stdout should include 'failed to load database fixtures'
            The stdout should include 'fixtures output'
            The stdout should include 'fixtures stderr'
            The stderr should be blank
        End

        It 'succeeds without a label'
            make() { printf 'fixtures output\n'; printf 'fixtures stderr\n' >&2; }

            When call install::database::load_fixtures dev
            The status should be success
            The stdout should include 'database fixtures loaded'
            The stdout should not include 'for test'
            The stdout should not include 'fixtures output'
            The stdout should not include 'fixtures stderr'
            The stderr should be blank
        End

        It 'succeeds with a label appended to messages'
            make() { :; }

            When call install::database::load_fixtures test ' for test'
            The status should be success
            The stdout should include 'database fixtures loaded for test'
            The stderr should be blank
        End

        It 'passes php_env to make seed'
            make() { printf '%s\n' "$@"; return 1; }

            When call install::database::load_fixtures test ' for test'
            The status should equal ${E_INSTALL_DB_FIXTURES}
            The stdout should include 'php_env=test'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::database
    # ==========================================================================
    Describe 'install::database'

        It 'fails when create fails'
            install::database::create() { printf 'install::database::create called\n'; return 2; }

            When call install::database dev
            The status should equal 2
            The stdout should include 'install::database::create called'
            The stderr should be blank
        End

        It 'fails when bootstrap_roles fails'
            install::database::create() { printf 'install::database::create called\n'; }
            install::database::bootstrap_roles() { printf 'install::database::bootstrap_roles called\n'; return 3; }

            When call install::database dev
            The status should equal 3
            The stdout should include 'install::database::create called'
            The stdout should include 'install::database::bootstrap_roles called'
            The stderr should be blank
        End

        It 'fails when migrate fails'
            install::database::create() { printf 'install::database::create called\n'; }
            install::database::bootstrap_roles() { printf 'install::database::bootstrap_roles called\n'; }
            install::database::migrate() { printf 'install::database::migrate called\n'; return 3; }

            When call install::database dev
            The status should equal 3
            The stdout should include 'install::database::create called'
            The stdout should include 'install::database::bootstrap_roles called'
            The stdout should include 'install::database::migrate called'
            The stderr should be blank
        End

        It 'fails when load_fixtures fails'
            install::database::create() { printf 'install::database::create called\n'; }
            install::database::bootstrap_roles() { printf 'install::database::bootstrap_roles called\n'; }
            install::database::migrate() { printf 'install::database::migrate called\n'; }
            install::database::load_fixtures() { printf 'install::database::load_fixtures called\n'; return 3; }

            When call install::database dev
            The status should equal 3
            The stdout should include 'install::database::create called'
            The stdout should include 'install::database::bootstrap_roles called'
            The stdout should include 'install::database::migrate called'
            The stdout should include 'install::database::load_fixtures called'
            The stderr should be blank
        End

        It 'succeeds for dev: sub-functions called with php_env'
            install::database::create() { printf 'install::database::create %s called\n' "$1"; }
            install::database::bootstrap_roles() { printf 'install::database::bootstrap_roles %s called\n' "$1"; }
            install::database::migrate() { printf 'install::database::migrate %s called\n' "$1"; }
            install::database::load_fixtures() { printf 'install::database::load_fixtures %s called\n' "$1"; }

            When call install::database dev
            The status should be success
            The stdout should include 'install::database::create dev called'
            The stdout should include 'install::database::bootstrap_roles dev called'
            The stdout should include 'install::database::migrate dev called'
            The stdout should include 'install::database::load_fixtures dev called'
            The stdout should not include 'for test'
            The stderr should be blank
        End

        It 'succeeds for test: sub-functions called with php_env'
            install::database::create() { printf 'install::database::create %s called\n' "$1"; }
            install::database::bootstrap_roles() { printf 'install::database::bootstrap_roles %s called\n' "$1"; }
            install::database::migrate() { printf 'install::database::migrate %s called\n' "$1"; }
            install::database::load_fixtures() { printf 'install::database::load_fixtures %s called\n' "$1"; }

            When call install::database test
            The status should be success
            The stdout should include 'install::database::create test called'
            The stdout should include 'install::database::bootstrap_roles test called'
            The stdout should include 'install::database::migrate test called'
            The stdout should include 'install::database::load_fixtures test called'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # install::main
    # ==========================================================================
    Describe 'install::main'

        install::configure::stop_app() { printf 'install::configure::stop_app called\n'; }
        install::configure::git_hooks() { printf 'install::configure::git_hooks called\n'; }
        install::configure::domain() { printf 'install::configure::domain called\n'; }
        install::configure::host_ids() { printf 'install::configure::host_ids called\n'; }
        install::configure::postgres_port() { printf 'install::configure::postgres_port called\n'; }
        install::configure::generate_tls_cert() { printf 'install::configure::generate_tls_cert called\n'; }
        install::docker::check_reachability() { printf 'install::docker::check_reachability called\n'; }
        install::docker::traefik() { printf 'install::docker::traefik called\n'; }
        install::docker::build_app_image() { printf 'install::docker::build_app_image called\n'; }
        install::docker::build_dev_tools_image() { printf 'install::docker::build_dev_tools_image called\n'; }
        install::app::composer_install() { printf 'install::app::composer_install called\n'; }
        install::app::fix_code_before_start() { printf 'install::app::fix_code_before_start called\n'; }
        install::app::generate_jwt_keys() { printf 'install::app::generate_jwt_keys called\n'; }
        install::app::launch() { printf 'install::app::launch called\n'; }
        install::database() { printf 'install::database %s called\n' "$1"; }

        It 'fails when it could not stop app'
            install::configure::stop_app() { printf 'install::configure::stop_app called\n'; return ${E_INSTALL_DOCKER_DOWN}; }

            When call install::main
            The status should equal ${E_INSTALL_DOCKER_DOWN}
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should not include 'install::configure::git_hooks called'
            The stdout should not include 'install::configure::host_ids called'
            The stdout should not include 'install::configure::postgres_port called'
            The stdout should not include 'install::configure::generate_tls_cert called'
            The stdout should not include 'Building Docker images'
            The stdout should not include 'install::docker::check_reachability called'
            The stdout should not include 'install::docker::traefik called'
            The stdout should not include 'install::docker::build_app_image called'
            The stdout should not include 'install::docker::build_dev_tools_image called'
            The stdout should not include 'Starting application'
            The stdout should not include 'install::app::composer_install called'
            The stdout should not include 'install::app::fix_code_before_start called'
            The stdout should not include 'install::app::generate_jwt_keys called'
            The stdout should not include 'install::app::launch called'
            The stdout should not include 'Initializing database'
            The stdout should not include 'install::database dev called'
            The stdout should not include 'install::database test called'
            The stderr should be blank
        End

        It 'fails when git hooks fails'
            install::configure::git_hooks() { printf 'install::configure::git_hooks called\n'; return 2; }

            When call install::main
            The status should equal 2
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should include 'install::configure::git_hooks called'
            The stdout should not include 'install::configure::domain called'
            The stdout should not include 'install::configure::host_ids called'
            The stdout should not include 'install::configure::postgres_port called'
            The stdout should not include 'install::configure::generate_tls_cert called'
            The stdout should not include 'Building Docker images'
            The stdout should not include 'install::docker::check_reachability called'
            The stdout should not include 'install::docker::traefik called'
            The stdout should not include 'install::docker::build_app_image called'
            The stdout should not include 'install::docker::build_dev_tools_image called'
            The stdout should not include 'Starting application'
            The stdout should not include 'install::app::composer_install called'
            The stdout should not include 'install::app::fix_code_before_start called'
            The stdout should not include 'install::app::generate_jwt_keys called'
            The stdout should not include 'install::app::launch called'
            The stdout should not include 'Initializing database'
            The stdout should not include 'install::database dev called'
            The stdout should not include 'install::database test called'
            The stderr should be blank
        End

        It 'fails when a wrong domain is provided'
            install::configure::domain() { printf 'install::configure::domain called\n'; return ${E_ARGS}; }

            When call install::main 'example.com/api'
            The status should equal ${E_ARGS}
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should include 'install::configure::git_hooks called'
            The stdout should include 'install::configure::domain called'
            The stdout should not include 'install::configure::host_ids called'
            The stdout should not include 'install::configure::postgres_port called'
            The stdout should not include 'install::configure::generate_tls_cert called'
            The stdout should not include 'Building Docker images'
            The stdout should not include 'install::docker::check_reachability called'
            The stdout should not include 'install::docker::traefik called'
            The stdout should not include 'install::docker::build_app_image called'
            The stdout should not include 'install::docker::build_dev_tools_image called'
            The stdout should not include 'Starting application'
            The stdout should not include 'install::app::composer_install called'
            The stdout should not include 'install::app::fix_code_before_start called'
            The stdout should not include 'install::app::generate_jwt_keys called'
            The stdout should not include 'install::app::launch called'
            The stdout should not include 'Initializing database'
            The stdout should not include 'install::database dev called'
            The stdout should not include 'install::database test called'
            The stderr should be blank
        End

        It 'fails when it could not configure host ids'
            install::configure::host_ids() { printf 'install::configure::host_ids called\n'; return ${E_INSTALL_CUSTOMIZE_DOCKER_ENV}; }

            When call install::main
            The status should equal ${E_INSTALL_CUSTOMIZE_DOCKER_ENV}
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should include 'install::configure::git_hooks called'
            The stdout should include 'install::configure::host_ids called'
            The stdout should not include 'install::configure::postgres_port called'
            The stdout should not include 'install::configure::generate_tls_cert called'
            The stdout should not include 'Building Docker images'
            The stdout should not include 'install::docker::check_reachability called'
            The stdout should not include 'install::docker::traefik called'
            The stdout should not include 'install::docker::build_app_image called'
            The stdout should not include 'install::docker::build_dev_tools_image called'
            The stdout should not include 'Starting application'
            The stdout should not include 'install::app::composer_install called'
            The stdout should not include 'install::app::fix_code_before_start called'
            The stdout should not include 'install::app::generate_jwt_keys called'
            The stdout should not include 'install::app::launch called'
            The stdout should not include 'Initializing database'
            The stdout should not include 'install::database dev called'
            The stdout should not include 'install::database test called'
            The stderr should be blank
        End

        It 'fails when it could not configure postgres port'
            install::configure::postgres_port() { printf 'install::configure::postgres_port called\n'; return ${E_INSTALL_CUSTOMIZE_DOCKER_ENV}; }

            When call install::main
            The status should equal ${E_INSTALL_CUSTOMIZE_DOCKER_ENV}
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should include 'install::configure::git_hooks called'
            The stdout should include 'install::configure::host_ids called'
            The stdout should include 'install::configure::postgres_port called'
            The stdout should not include 'install::configure::generate_tls_cert called'
            The stdout should not include 'Building Docker images'
            The stdout should not include 'install::docker::check_reachability called'
            The stdout should not include 'install::docker::traefik called'
            The stdout should not include 'install::docker::build_app_image called'
            The stdout should not include 'install::docker::build_dev_tools_image called'
            The stdout should not include 'Starting application'
            The stdout should not include 'install::app::composer_install called'
            The stdout should not include 'install::app::fix_code_before_start called'
            The stdout should not include 'install::app::generate_jwt_keys called'
            The stdout should not include 'install::app::launch called'
            The stdout should not include 'Initializing database'
            The stdout should not include 'install::database dev called'
            The stdout should not include 'install::database test called'
            The stderr should be blank
        End

        It 'fails when it could not generate tls certificate'
            install::configure::generate_tls_cert() { printf 'install::configure::generate_tls_cert called\n'; return ${E_INSTALL_CERT}; }

            When call install::main
            The status should equal ${E_INSTALL_CERT}
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should include 'install::configure::git_hooks called'
            The stdout should include 'install::configure::host_ids called'
            The stdout should include 'install::configure::postgres_port called'
            The stdout should include 'install::configure::generate_tls_cert called'
            The stdout should not include 'Building Docker images'
            The stdout should not include 'install::docker::check_reachability called'
            The stdout should not include 'install::docker::traefik called'
            The stdout should not include 'install::docker::build_app_image called'
            The stdout should not include 'install::docker::build_dev_tools_image called'
            The stdout should not include 'Starting application'
            The stdout should not include 'install::app::composer_install called'
            The stdout should not include 'install::app::fix_code_before_start called'
            The stdout should not include 'install::app::generate_jwt_keys called'
            The stdout should not include 'install::app::launch called'
            The stdout should not include 'Initializing database'
            The stdout should not include 'install::database dev called'
            The stdout should not include 'install::database test called'
            The stderr should be blank
        End

        It 'fails when docker is not reachable'
            install::docker::check_reachability() { printf 'install::docker::check_reachability called\n'; return ${E_INSTALL_DOCKER_NOT_RUNNING}; }

            When call install::main
            The status should equal ${E_INSTALL_DOCKER_NOT_RUNNING}
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should include 'install::configure::git_hooks called'
            The stdout should include 'install::configure::host_ids called'
            The stdout should include 'install::configure::postgres_port called'
            The stdout should include 'install::configure::generate_tls_cert called'
            The stdout should include 'Building Docker images'
            The stdout should include 'install::docker::check_reachability called'
            The stdout should not include 'install::docker::traefik called'
            The stdout should not include 'install::docker::build_app_image called'
            The stdout should not include 'install::docker::build_dev_tools_image called'
            The stdout should not include 'Starting application'
            The stdout should not include 'install::app::composer_install called'
            The stdout should not include 'install::app::fix_code_before_start called'
            The stdout should not include 'install::app::generate_jwt_keys called'
            The stdout should not include 'install::app::launch called'
            The stdout should not include 'Initializing database'
            The stdout should not include 'install::database dev called'
            The stdout should not include 'install::database test called'
            The stderr should be blank
        End

        It 'fails when traefik fails to start'
            install::docker::traefik() { printf 'install::docker::traefik called\n'; return ${E_INSTALL_TRAEFIK_START}; }

            When call install::main
            The status should equal ${E_INSTALL_TRAEFIK_START}
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should include 'install::configure::git_hooks called'
            The stdout should include 'install::configure::host_ids called'
            The stdout should include 'install::configure::postgres_port called'
            The stdout should include 'install::configure::generate_tls_cert called'
            The stdout should include 'Building Docker images'
            The stdout should include 'install::docker::check_reachability called'
            The stdout should include 'install::docker::traefik called'
            The stdout should not include 'install::docker::build_app_image called'
            The stdout should not include 'install::docker::build_dev_tools_image called'
            The stdout should not include 'Starting application'
            The stdout should not include 'install::app::composer_install called'
            The stdout should not include 'install::app::fix_code_before_start called'
            The stdout should not include 'install::app::generate_jwt_keys called'
            The stdout should not include 'install::app::launch called'
            The stdout should not include 'Initializing database'
            The stdout should not include 'install::database dev called'
            The stdout should not include 'install::database test called'
            The stderr should be blank
        End

        It 'fails when it could not build docker image'
            install::docker::build_app_image() { printf 'install::docker::build_app_image called\n'; return ${E_INSTALL_APP_IMAGE}; }

            When call install::main
            The status should equal ${E_INSTALL_APP_IMAGE}
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should include 'install::configure::git_hooks called'
            The stdout should include 'install::configure::host_ids called'
            The stdout should include 'install::configure::postgres_port called'
            The stdout should include 'install::configure::generate_tls_cert called'
            The stdout should include 'Building Docker images'
            The stdout should include 'install::docker::check_reachability called'
            The stdout should include 'install::docker::traefik called'
            The stdout should include 'install::docker::build_app_image called'
            The stdout should not include 'install::docker::build_dev_tools_image called'
            The stdout should not include 'Starting application'
            The stdout should not include 'install::app::composer_install called'
            The stdout should not include 'install::app::fix_code_before_start called'
            The stdout should not include 'install::app::generate_jwt_keys called'
            The stdout should not include 'install::app::launch called'
            The stdout should not include 'Initializing database'
            The stdout should not include 'install::database dev called'
            The stdout should not include 'install::database test called'
            The stderr should be blank
        End

        It 'fails when it could not build dev docker image'
            install::docker::build_dev_tools_image() { printf 'install::docker::build_dev_tools_image called\n'; return ${E_INSTALL_DEV_TOOLS_IMAGE}; }

            When call install::main
            The status should equal ${E_INSTALL_DEV_TOOLS_IMAGE}
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should include 'install::configure::git_hooks called'
            The stdout should include 'install::configure::host_ids called'
            The stdout should include 'install::configure::postgres_port called'
            The stdout should include 'install::configure::generate_tls_cert called'
            The stdout should include 'Building Docker images'
            The stdout should include 'install::docker::check_reachability called'
            The stdout should include 'install::docker::traefik called'
            The stdout should include 'install::docker::build_app_image called'
            The stdout should include 'install::docker::build_dev_tools_image called'
            The stdout should not include 'Starting application'
            The stdout should not include 'install::app::composer_install called'
            The stdout should not include 'install::app::fix_code_before_start called'
            The stdout should not include 'install::app::generate_jwt_keys called'
            The stdout should not include 'install::app::launch called'
            The stdout should not include 'Initializing database'
            The stdout should not include 'install::database dev called'
            The stdout should not include 'install::database test called'
            The stderr should be blank
        End

        It 'fails when it could not install composer packages'
            install::app::composer_install() { printf 'install::app::composer_install called\n'; return ${E_INSTALL_COMPOSER}; }

            When call install::main
            The status should equal ${E_INSTALL_COMPOSER}
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should include 'install::configure::git_hooks called'
            The stdout should include 'install::configure::host_ids called'
            The stdout should include 'install::configure::postgres_port called'
            The stdout should include 'install::configure::generate_tls_cert called'
            The stdout should include 'Building Docker images'
            The stdout should include 'install::docker::check_reachability called'
            The stdout should include 'install::docker::traefik called'
            The stdout should include 'install::docker::build_app_image called'
            The stdout should include 'install::docker::build_dev_tools_image called'
            The stdout should include 'Starting application'
            The stdout should include 'install::app::composer_install called'
            The stdout should not include 'install::app::fix_code_before_start called'
            The stdout should not include 'install::app::generate_jwt_keys called'
            The stdout should not include 'install::app::launch called'
            The stdout should not include 'Initializing database'
            The stdout should not include 'install::database dev called'
            The stdout should not include 'install::database test called'
            The stderr should be blank
        End

        It 'does not fail when it could not fix code before start'
            install::app::fix_code_before_start() { printf 'install::app::fix_code_before_start called\n'; return 2; }

            When call install::main
            The status should be success
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should include 'install::configure::git_hooks called'
            The stdout should include 'install::configure::host_ids called'
            The stdout should include 'install::configure::postgres_port called'
            The stdout should include 'install::configure::generate_tls_cert called'
            The stdout should include 'Building Docker images'
            The stdout should include 'install::docker::check_reachability called'
            The stdout should include 'install::docker::traefik called'
            The stdout should include 'install::docker::build_app_image called'
            The stdout should include 'install::docker::build_dev_tools_image called'
            The stdout should include 'Starting application'
            The stdout should include 'install::app::composer_install called'
            The stdout should include 'install::app::fix_code_before_start called'
            The stdout should include 'install::app::generate_jwt_keys called'
            The stdout should include 'install::app::launch called'
            The stdout should include 'Initializing database'
            The stdout should include 'install::database dev called'
            The stdout should include 'install::database test called'
            The stderr should be blank
        End

        It 'fails when generate_jwt_keys fails'
            install::app::generate_jwt_keys() { printf 'install::app::generate_jwt_keys called\n'; return ${E_INSTALL_JWT_KEYS}; }

            When call install::main
            The status should equal ${E_INSTALL_JWT_KEYS}
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should include 'install::configure::git_hooks called'
            The stdout should include 'install::configure::host_ids called'
            The stdout should include 'install::configure::postgres_port called'
            The stdout should include 'install::configure::generate_tls_cert called'
            The stdout should include 'Building Docker images'
            The stdout should include 'install::docker::check_reachability called'
            The stdout should include 'install::docker::traefik called'
            The stdout should include 'install::docker::build_app_image called'
            The stdout should include 'install::docker::build_dev_tools_image called'
            The stdout should include 'Starting application'
            The stdout should include 'install::app::composer_install called'
            The stdout should include 'install::app::fix_code_before_start called'
            The stdout should include 'install::app::generate_jwt_keys called'
            The stdout should not include 'install::app::launch called'
            The stdout should not include 'Initializing database'
            The stdout should not include 'install::database dev called'
            The stdout should not include 'install::database test called'
            The stderr should be blank
        End

        It 'fails when it could not start the docker app'
            install::app::launch() { printf 'install::app::launch called\n'; return ${E_INSTALL_LAUNCH}; }

            When call install::main
            The status should equal ${E_INSTALL_LAUNCH}
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should include 'install::configure::git_hooks called'
            The stdout should include 'install::configure::host_ids called'
            The stdout should include 'install::configure::postgres_port called'
            The stdout should include 'install::configure::generate_tls_cert called'
            The stdout should include 'Building Docker images'
            The stdout should include 'install::docker::check_reachability called'
            The stdout should include 'install::docker::traefik called'
            The stdout should include 'install::docker::build_app_image called'
            The stdout should include 'install::docker::build_dev_tools_image called'
            The stdout should include 'Starting application'
            The stdout should include 'install::app::composer_install called'
            The stdout should include 'install::app::fix_code_before_start called'
            The stdout should include 'install::app::generate_jwt_keys called'
            The stdout should include 'install::app::launch called'
            The stdout should not include 'Initializing database'
            The stdout should not include 'install::database dev called'
            The stdout should not include 'install::database test called'
            The stderr should be blank
        End

        It 'fails when database dev install fails'
            install::database() {
                printf 'install::database %s called\n' "$1"
                [[ "$1" != 'dev' ]] || return ${E_INSTALL_DB_CREATE}
            }

            When call install::main
            The status should equal ${E_INSTALL_DB_CREATE}
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should include 'install::configure::git_hooks called'
            The stdout should include 'install::configure::host_ids called'
            The stdout should include 'install::configure::postgres_port called'
            The stdout should include 'install::configure::generate_tls_cert called'
            The stdout should include 'Building Docker images'
            The stdout should include 'install::docker::check_reachability called'
            The stdout should include 'install::docker::traefik called'
            The stdout should include 'install::docker::build_app_image called'
            The stdout should include 'install::docker::build_dev_tools_image called'
            The stdout should include 'Starting application'
            The stdout should include 'install::app::composer_install called'
            The stdout should include 'install::app::fix_code_before_start called'
            The stdout should include 'install::app::generate_jwt_keys called'
            The stdout should include 'install::app::launch called'
            The stdout should include 'Initializing database'
            The stdout should include 'install::database dev called'
            The stdout should not include 'install::database test called'
            The stderr should be blank
        End

        It 'fails when database test install fails'
            install::database() {
                printf 'install::database %s called\n' "$1"
                [[ "$1" != 'test' ]] || return ${E_INSTALL_DB_CREATE}
            }

            When call install::main
            The status should equal ${E_INSTALL_DB_CREATE}
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should include 'install::configure::git_hooks called'
            The stdout should include 'install::configure::host_ids called'
            The stdout should include 'install::configure::postgres_port called'
            The stdout should include 'install::configure::generate_tls_cert called'
            The stdout should include 'Building Docker images'
            The stdout should include 'install::docker::check_reachability called'
            The stdout should include 'install::docker::traefik called'
            The stdout should include 'install::docker::build_app_image called'
            The stdout should include 'install::docker::build_dev_tools_image called'
            The stdout should include 'Starting application'
            The stdout should include 'install::app::composer_install called'
            The stdout should include 'install::app::fix_code_before_start called'
            The stdout should include 'install::app::generate_jwt_keys called'
            The stdout should include 'install::app::launch called'
            The stdout should include 'Initializing database'
            The stdout should include 'install::database dev called'
            The stdout should include 'install::database test called'
            The stderr should be blank
        End

        It 'succeeds when all task succeed'
            When call install::main
            The status should be success
            The stdout should include 'Configuring project'
            The stdout should include 'install::configure::stop_app called'
            The stdout should include 'install::configure::git_hooks called'
            The stdout should include 'install::configure::host_ids called'
            The stdout should include 'install::configure::postgres_port called'
            The stdout should include 'install::configure::generate_tls_cert called'
            The stdout should include 'Building Docker images'
            The stdout should include 'install::docker::check_reachability called'
            The stdout should include 'install::docker::traefik called'
            The stdout should include 'install::docker::build_app_image called'
            The stdout should include 'install::docker::build_dev_tools_image called'
            The stdout should include 'Starting application'
            The stdout should include 'install::app::composer_install called'
            The stdout should include 'install::app::fix_code_before_start called'
            The stdout should include 'install::app::generate_jwt_keys called'
            The stdout should include 'install::app::launch called'
            The stdout should include 'Initializing database'
            The stdout should include 'install::database dev called'
            The stdout should include 'install::database test called'
            The stderr should be blank
        End

    End

End
