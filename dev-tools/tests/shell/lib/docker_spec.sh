Describe 'dev-tools/lib/docker.sh'
    TEST_FLAG=true
    Include lib/docker.sh

    # Isolate PATH so real system binaries are not found.
    # Shell functions (mocks) are still resolved by name, so Mock still works.
    empty_path() { PATH="/no-such-path-$$"; }

    # ==========================================================================
    # docker::is_installed
    # ==========================================================================
    Describe 'docker::is_installed'

        BeforeAll 'empty_path'

        It 'returns 1 when docker binary is not in PATH'
            When call docker::is_installed
            The status should equal 1
            The stdout should be blank
            The stderr should be blank
        End

        It 'returns 0 when docker binary is found'
            docker() { :; }

            When call docker::is_installed
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

    End

    # ==========================================================================
    # docker::is_running
    # ==========================================================================
    Describe 'docker::is_running'

        It 'returns 1 when docker info fails'
            docker() { return 1; }

            When call docker::is_running
            The status should equal 1
            The stdout should be blank
            The stderr should be blank
        End

        It 'returns 0 when docker info succeeds'
            docker() { :; }

            When call docker::is_running
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

    End

    # ==========================================================================
    # docker::app::build
    # ==========================================================================
    Describe 'docker::app::build'

        It 'calls docker compose build'
            docker() { printf '%s\n' "$*"; }

            When call docker::app::build
            The status should be success
            The stdout should include 'compose'
            The stdout should include 'build'
            The stderr should be blank
        End

        It 'includes the compose file path'
            docker() { printf '%s\n' "$*"; }

            When call docker::app::build
            The status should be success
            The stdout should include 'ops/docker/compose.yaml'
            The stderr should be blank
        End

        It 'propagates docker compose failure'
            docker() { return 99; }

            When call docker::app::build
            The status should equal 99
            The stdout should be blank
            The stderr should be blank
        End

    End

    # ==========================================================================
    # docker::db::resolve_db_name
    # ==========================================================================
    Describe 'docker::db::resolve_db_name'

        wrapper::docker::db::resolve_db_name() {
            local -i exit_status
            local real_project_root
            local tmp_dir

            tmp_dir="$(mktemp -d -t shellspec-db-create.XXXXXXXXXX)"
            real_project_root="${PROJECT_ROOT:-}"
            PROJECT_ROOT="${tmp_dir}"
            mkdir -p "${tmp_dir}/ops/docker"
            printf 'DB_NAME=app_dev\n' > "${tmp_dir}/ops/docker/.env"

            docker::db::resolve_db_name "$@"
            exit_status=$?

            rm -r "${tmp_dir}"
            PROJECT_ROOT="${real_project_root}"

            return "${exit_status}"
        }

        It 'returns the base DB_NAME for dev'
            When call wrapper::docker::db::resolve_db_name dev
            The status should be success
            The stdout should equal 'app_dev'
            The stderr should be blank
        End

        It 'returns DB_NAME with _test suffix for test'
            When call wrapper::docker::db::resolve_db_name test
            The status should be success
            The stdout should equal 'app_dev_test'
            The stderr should be blank
        End

        It 'applies ops/docker/.env.local override'
            wrapper::docker::db::resolve_db_name() {
                local -i exit_status
                local real_project_root
                local tmp_dir

                tmp_dir="$(mktemp -d -t shellspec-db-create.XXXXXXXXXX)"
                real_project_root="${PROJECT_ROOT:-}"
                PROJECT_ROOT="${tmp_dir}"
                mkdir -p "${tmp_dir}/ops/docker"
                printf 'DB_NAME=app_dev\n' > "${tmp_dir}/ops/docker/.env"
                printf 'DB_NAME=custom_db\n' > "${tmp_dir}/ops/docker/.env.local"

                docker::db::resolve_db_name "$@"
                exit_status=$?

                rm -r "${tmp_dir}"
                PROJECT_ROOT="${real_project_root}"

                return "${exit_status}"
            }

            When call wrapper::docker::db::resolve_db_name dev
            The status should be success
            The stdout should equal 'custom_db'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # docker::db::resolve_role_name
    # ==========================================================================
    Describe 'docker::db::resolve_role_name'

        wrapper::docker::db::resolve_role_name() {
            local -i exit_status
            local real_project_root
            local tmp_dir

            tmp_dir="$(mktemp -d -t shellspec-db-create.XXXXXXXXXX)"
            real_project_root="${PROJECT_ROOT:-}"
            PROJECT_ROOT="${tmp_dir}"
            mkdir -p "${tmp_dir}/ops/docker"
            printf 'POSTGRES_USER=custom_role\n' > "${tmp_dir}/ops/docker/.env"

            docker::db::resolve_role_name "$@"
            exit_status=$?

            rm -r "${tmp_dir}"
            PROJECT_ROOT="${real_project_root}"

            return "${exit_status}"
        }

        It 'returns the POSTGRES_USER custom_role'
            When call wrapper::docker::db::resolve_role_name dev
            The status should be success
            The stdout should equal 'custom_role'
            The stderr should be blank
        End

        It 'applies ops/docker/.env.local override'
            wrapper::docker::db::resolve_role_name() {
                local -i exit_status
                local real_project_root
                local tmp_dir

                tmp_dir="$(mktemp -d -t shellspec-db-create.XXXXXXXXXX)"
                real_project_root="${PROJECT_ROOT:-}"
                PROJECT_ROOT="${tmp_dir}"
                mkdir -p "${tmp_dir}/ops/docker"
                printf 'POSTGRES_USER=custom_role\n' > "${tmp_dir}/ops/docker/.env"
                printf 'POSTGRES_USER=overridden_role\n' > "${tmp_dir}/ops/docker/.env.local"

                docker::db::resolve_role_name "$@"
                exit_status=$?

                rm -r "${tmp_dir}"
                PROJECT_ROOT="${real_project_root}"

                return "${exit_status}"
            }

            When call wrapper::docker::db::resolve_role_name dev
            The status should be success
            The stdout should equal 'overridden_role'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # docker::db::exec_psql
    # ==========================================================================
    Describe 'docker::db::exec_psql'
        docker::db::resolve_db_name() { printf 'sourced_db_name%s' "$1"; }
        docker::db::resolve_role_name() { printf 'sourced_role'; }
        docker() { printf '%s\n' "$*"; }

        Describe 'parses args'

            It 'accepts --db-name'
                When call docker::db::exec_psql --db-name custom_db 'SELECT 1'
                The status should be success
                The stdout should include '-U sourced_role custom_db'
                The stderr should be blank
            End

            It 'fails when --db-name is not followed by an argument'
                When call docker::db::exec_psql 'SELECT 1' --db-name
                The status should equal 1
                The stdout should be blank
                The stderr should equal 'docker::db::exec_psql: error: --db-name requires a value'
            End

            It 'uses default db name from dotenv files when --db-name is not provided'
                When call docker::db::exec_psql 'SELECT 1'
                The status should be success
                The stdout should include '-U sourced_role sourced_db_name'
                The stderr should be blank
            End

            It 'fails when --db-name is not provided and could not find default db name from dotenv files'
                docker::db::resolve_db_name() { printf ''; }

                When call docker::db::exec_psql 'SELECT 1'
                The status should equal 1
                The stdout should be blank
                The stderr should equal 'docker::db::exec_psql: error: could not guess db name. Please pass --db-name <name>'
            End

            It 'accepts --db-role'
                When call docker::db::exec_psql --db-role custom_role 'SELECT 1'
                The status should be success
                The stdout should include '-U custom_role'
                The stderr should be blank
            End

            It 'fails when --db-role is not followed by an argument'
                When call docker::db::exec_psql 'SELECT 1' --db-role
                The status should equal 1
                The stdout should be blank
                The stderr should equal 'docker::db::exec_psql: error: --db-role requires a value'
            End

            It 'uses default role name from dotenv files when --db-role is not provided'
                When call docker::db::exec_psql 'SELECT 1'
                The status should be success
                The stdout should include '-U sourced_role'
                The stderr should be blank
            End

            It 'fails when --db-role is not provided and could not find default db role from dotenv files'
                docker::db::resolve_role_name() { printf ''; }

                When call docker::db::exec_psql 'SELECT 1'
                The status should equal 1
                The stdout should be blank
                The stderr should equal 'docker::db::exec_psql: error: could not guess db role. Please pass --db-role <name>'
            End

            It 'accepts --php-env'
                When call docker::db::exec_psql --php-env _test 'SELECT 1'
                The status should be success
                The stdout should include 'sourced_db_name_test'
                The stderr should be blank
            End

            It 'fails when --php-env is not followed by an argument'
                When call docker::db::exec_psql 'SELECT 1' --php-env
                The status should equal 1
                The stdout should be blank
                The stderr should equal 'docker::db::exec_psql: error: --php-env requires a value'
            End

            It 'accepts -v'
                When call docker::db::exec_psql -v my_var=value 'SELECT 1'
                The status should be success
                The stdout should include '-v my_var=value'
                The stderr should be blank
            End

            It 'accepts multiples -v'
                When call docker::db::exec_psql -v my_var=value -v my_other_var=other-value 'SELECT 1'
                The status should be success
                The stdout should include '-v my_var=value'
                The stdout should include '-v my_other_var=other-value'
                The stderr should be blank
            End

            It 'fails when -v is not followed by an argument'
                When call docker::db::exec_psql 'SELECT 1' -v
                The status should equal 1
                The stdout should be blank
                The stderr should equal 'docker::db::exec_psql: error: -v requires a value'
            End

        End

        It 'calls docker compose exec -T db psql with forwarded args'
            When call docker::db::exec_psql 'SELECT 1'
            The status should be success
            The stdout should include 'exec -T db psql -U sourced_role sourced_db_name -tAc SELECT 1'
            The stderr should be blank
        End

        It 'passes stdin through to psql'
            docker() { cat; }

            wrapper::exec_psql_with_stdin() {
                printf 'SELECT 1;' | docker::db::exec_psql
            }

            When call wrapper::exec_psql_with_stdin
            The status should be success
            The stdout should equal 'SELECT 1;'
            The stderr should be blank
        End

        It 'propagates docker compose failure'
            docker() { return 2; }

            When call docker::db::exec_psql 'SELECT 1'
            The status should equal 2
            The stdout should be blank
            The stderr should be blank
        End

        It 'fails when no sql queries is provided as argument or to stdin'
            When call docker::db::exec_psql --db-name custom_db_name --db-role custom_role_name --php-env 'test' -v var1=value1 -v var2=value2
            The status should equal 1
            The stdout should be blank
            The stderr should equal 'docker::db::exec_psql: error: missing query to execute'
        End

    End

    # ==========================================================================
    # docker::dev_tools::image_name
    # ==========================================================================
    Describe 'docker::dev_tools::image_name'

        wrapper::docker::dev_tools::image_name() {
            local real_dev_image
            local real_project_root
            local tmp_dir

            real_dev_image="${DEV_IMAGE:-}"
            real_project_root="${PROJECT_ROOT:-}"
            tmp_dir="$(mktemp -d -t shellcheck-docker.XXXXXXXXXX)"
            PROJECT_ROOT="${tmp_dir}"
            unset DEV_IMAGE

            "$@"  # optional setup callback

            local -i exit_status
            docker::dev_tools::image_name
            exit_status=$?

            PROJECT_ROOT="${real_project_root}"
            [[ -n "${real_dev_image}" ]] && DEV_IMAGE="${real_dev_image}" || unset DEV_IMAGE
            rm -r "${tmp_dir}"

            return "${exit_status}"
        }

        noop() { :; }

        write_env() {
            mkdir -p "${PROJECT_ROOT}/ops/docker"
            printf 'DEV_IMAGE=%s\n' "$1" > "${PROJECT_ROOT}/ops/docker/.env"
        }

        write_env_local() {
            mkdir -p "${PROJECT_ROOT}/ops/docker"
            printf 'DEV_IMAGE=%s\n' "$1" > "${PROJECT_ROOT}/ops/docker/.env.local"
        }

        It 'returns DEV_IMAGE from environment when set'
            DEV_IMAGE=env-image
            When call docker::dev_tools::image_name
            The status should be success
            The stdout should equal 'env-image'
            The stderr should be blank
        End

        It 'falls back to dev-tools when no env var and no ops/docker/.env files'
            When call wrapper::docker::dev_tools::image_name noop
            The status should be success
            The stdout should equal 'dev-tools'
            The stderr should be blank
        End

        It 'reads from ops/docker/.env when DEV_IMAGE is not in environment'
            When call wrapper::docker::dev_tools::image_name write_env dot-env-image
            The status should be success
            The stdout should equal 'dot-env-image'
            The stderr should be blank
        End

        It 'ops/docker/.env.local overrides ops/docker/.env'
            setup() {
                write_env dot-env-image
                write_env_local dot-env-local-image
            }

            When call wrapper::docker::dev_tools::image_name setup
            The status should be success
            The stdout should equal 'dot-env-local-image'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # docker::dev_tools::ensure
    # ==========================================================================
    Describe 'docker::dev_tools::ensure'

        It 'succeeds without building when image exists'
            docker() {
                case "$*" in
                    *'image inspect'*) return 0 ;;
                    *) return 1 ;;
                esac
            }

            When call docker::dev_tools::ensure 'test-image'
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'builds when image does not exist'
            docker() {
                case "$*" in
                    *'image inspect'*) return 1 ;;
                    *) return 0 ;;
                esac
            }

            When call docker::dev_tools::ensure 'test-image'
            The status should be success
            The stdout should be blank
            The stderr should include 'test-image'
            The stderr should include 'building'
        End

        It 'propagates build failure'
            docker() {
                case "$*" in
                    *'image inspect'*) return 1 ;;
                    *) return 2 ;;
                esac
            }

            When call docker::dev_tools::ensure 'test-image'
            The status should equal 2
            The stdout should be blank
            The stderr should include 'building'
        End

    End

    # ==========================================================================
    # docker::dev_tools::fill_run_args
    # ==========================================================================
    Describe 'docker::dev_tools::fill_run_args'
        docker::dev_tools::image_name() { printf 'dev_tools_image'; }
        docker::dev_tools::ensure() { :; }
        id() { printf '1000'; }

        wrapper::docker::dev_tools::fill_run_args() {
            local -i exit_status
            local real_project_root
            local -a ref
            local tmp_dir

            real_project_root="${PROJECT_ROOT:-}"
            tmp_dir="$(mktemp -d -t shellcheck-docker.XXXXXXXXXX)"
            PROJECT_ROOT="${tmp_dir}"
            mkdir -p "${tmp_dir}/ops/docker"
            touch "${tmp_dir}/ops/docker/compose.yaml"

            docker::dev_tools::fill_run_args ref "$@"
            exit_status=$?

            PROJECT_ROOT="${real_project_root}"
            rm -r "${tmp_dir}"

            if [[ -v ref && "${#ref[@]}" -gt 0 ]]
            then
                printf 'args: %s\n' "${ref[@]}"
            fi

            return "${exit_status}"
        }

        It 'includes default arguments'
            When call wrapper::docker::dev_tools::fill_run_args
            The status should be success
            The line 1 of stdout should equal 'args: run'
            The line 2 of stdout should equal 'args: --rm'
            The line 3 of stdout should equal 'args: -v'
            The line 4 of stdout should include ':/work'
            The line 5 of stdout should equal 'args: --user'
            The line 6 of stdout should equal 'args: 1000:1000'
            The line 7 of stdout should equal 'args: dev_tools_image'
            The stderr should be blank
        End

        It 'includes custom arguments'
            When call wrapper::docker::dev_tools::fill_run_args -T --no-deps
            The status should be success
            The line 1 of stdout should equal 'args: run'
            The line 2 of stdout should equal 'args: --rm'
            The line 3 of stdout should equal 'args: -v'
            The line 4 of stdout should include ':/work'
            The line 5 of stdout should equal 'args: --user'
            The line 6 of stdout should equal 'args: 1000:1000'
            The line 7 of stdout should equal 'args: -T'
            The line 8 of stdout should equal 'args: --no-deps'
            The line 9 of stdout should equal 'args: dev_tools_image'
            The stderr should be blank
        End

        It 'returns 1 when image does not exist and fails to build'
            docker::dev_tools::ensure() { return 2; }

            When call wrapper::docker::dev_tools::fill_run_args
            The status should equal 1
            The stdout should be blank
            The stderr should be blank
        End

    End

    # ==========================================================================
    # docker::dev_tools::build
    # ==========================================================================
    Describe 'docker::dev_tools::build'

        docker::dev_tools::image_name() { printf 'test-dev-tools'; }

        It 'calls docker build with the dev-tools image name and Dockerfile'
            docker() { printf '%s\n' "$*"; }

            When call docker::dev_tools::build
            The status should be success
            The stdout should include 'build'
            The stdout should include '-t'
            The stdout should include 'test-dev-tools'
            The stdout should include 'ops/docker/dev-tools/Dockerfile'
            The stderr should be blank
        End

        It 'propagates docker build failure'
            docker() { return 2; }

            When call docker::dev_tools::build
            The status should equal 2
            The stdout should be blank
            The stderr should be blank
        End

    End

    # ==========================================================================
    # docker::dev_tools::run_commitlint
    # ==========================================================================
    Describe 'docker::dev_tools::run_commitlint'

        docker::dev_tools::fill_run_args() {
            local -n _ref="$1"
            shift
            _ref=(run --rm)
        }

        It 'invokes commitlint in the dev-tools container'
            docker() { printf '%s\n' "$*"; }

            When call docker::dev_tools::run_commitlint
            The status should be success
            The stdout should include 'commitlint'
            The stdout should include 'commitlint.config.cjs'
            The stderr should be blank
        End

        It 'passes stdin through to docker'
            docker() { cat; }

            wrapper::run_commitlint_with_stdin() {
                printf 'hello from stdin' | docker::dev_tools::run_commitlint
            }

            When call wrapper::run_commitlint_with_stdin
            The status should be success
            The stdout should equal 'hello from stdin'
            The stderr should be blank
        End

        It 'propagates docker failure'
            docker() { return 1; }

            When call docker::dev_tools::run_commitlint
            The status should equal 1
            The stdout should be blank
            The stderr should be blank
        End

    End

    # ==========================================================================
    # docker::traefik::running_id
    # ==========================================================================
    Describe 'docker::traefik::running_id'

        It 'returns the container ID when traefik is running'
            docker() { printf 'abc123\n'; }

            When call docker::traefik::running_id
            The status should be success
            The stdout should equal 'abc123'
            The stderr should be blank
        End

        It 'returns empty output when traefik is not running'
            docker() { :; }

            When call docker::traefik::running_id
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'propagates docker failure'
            docker() { return 1; }

            When call docker::traefik::running_id
            The status should equal 1
            The stdout should be blank
            The stderr should be blank
        End

    End

    # ==========================================================================
    # docker::traefik::start
    # ==========================================================================
    Describe 'docker::traefik::start'

        It 'calls docker compose up -d for the traefik compose file'
            docker() { printf '%s\n' "$*"; }

            When call docker::traefik::start
            The status should be success
            The stdout should include 'compose'
            The stdout should include 'ops/docker/traefik/compose.yaml'
            The stdout should include 'up'
            The stdout should include '-d'
            The stderr should be blank
        End

        It 'propagates docker compose failure'
            docker() { return 2; }

            When call docker::traefik::start
            The status should equal 2
            The stdout should be blank
            The stderr should be blank
        End

    End

End
