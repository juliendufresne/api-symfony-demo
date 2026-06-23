Describe 'dev-tools/lib/db-create.sh'
    TEST_FLAG=true
    Include lib/db-create.sh

    # ==========================================================================
    # db::create
    # ==========================================================================
    Describe 'db::create'
        db::create::resolve_db_name() { :; }

        wrapper::db::create() {
            local -i exit_status
            local real_project_root
            local tmp_dir

            tmp_dir="$(mktemp -d -t shellspec-db-create.XXXXXXXXXX)"
            real_project_root="${PROJECT_ROOT:-}"
            PROJECT_ROOT="${tmp_dir}"
            mkdir -p "${tmp_dir}/dev-tools/docker"
            printf 'POSTGRES_USER=postgres\nDB_NAME=app_dev\n' > "${tmp_dir}/dev-tools/docker/.env"

            db::create "$@"
            exit_status=$?

            rm -r "${tmp_dir}"
            PROJECT_ROOT="${real_project_root}"

            return "${exit_status}"
        }

        # ── strict mode (no --allow-no-creation) ─────────────────────────────

        It 'returns 3 when the existence check psql call fails'
            docker::db::exec_psql() { printf 'check output\n'; printf 'check stderr\n' >&2; return 2; }

            When call wrapper::db::create dev
            The status should equal 3
            The stdout should be blank
            The stderr should include 'check output'
            The stderr should include 'check stderr'
        End

        It 'returns 4 when the database already exists'
            docker::db::exec_psql() { [[ "$*" == *'SELECT 1'* ]] && printf '1\n' || :; }

            When call wrapper::db::create dev
            The status should equal 4
            The stdout should be blank
            The stderr should be blank
        End

        It 'returns 5 when the CREATE DATABASE command fails'
            docker::db::exec_psql() {
                case "$*" in
                    *'SELECT 1'*) printf 'select output\n'; printf 'select stderr\n' >&2; return 0 ;;
                    *) printf 'create output\n'; printf 'create stderr\n' >&2; return 2 ;;
                esac
            }

            When call wrapper::db::create dev
            The status should equal 5
            The stdout should be blank
            The stderr should not include 'select stderr'
            The stderr should include 'create output'
            The stderr should include 'create stderr'
        End

        It 'returns 0 when the database is created successfully'
            docker::db::exec_psql() { :; }

            When call wrapper::db::create dev
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        # ── allow-no-creation mode ────────────────────────────────────────────

        It 'returns 0 when the database already exists in allow-no-creation mode'
            docker::db::exec_psql() { [[ "$*" == *'SELECT 1'* ]] && printf '1\n' || :; }

            When call wrapper::db::create --allow-no-creation dev
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'returns 0 when the database is created in allow-no-creation mode'
            docker::db::exec_psql() { :; }

            When call wrapper::db::create --allow-no-creation dev
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'returns 1 when existence check fails in allow-no-creation mode'
            docker::db::exec_psql() { return 7; }

            When call wrapper::db::create --allow-no-creation dev
            The status should equal 1
            The stdout should be blank
            The stderr should be blank
        End

        It 'returns 1 when CREATE DATABASE fails in allow-no-creation mode'
            docker::db::exec_psql() {
                case "$*" in
                    *'SELECT 1'*) return 0 ;;
                    *) return 9 ;;
                esac
            }

            When call wrapper::db::create --allow-no-creation dev
            The status should equal 1
            The stdout should be blank
            The stderr should be blank
        End

        # ── --db-name option ──────────────────────────────────────────────────

        It 'uses --db-name instead of resolving from php_env'
            docker::db::exec_psql() { printf '%s\n' "$*"; return 1; }

            When call wrapper::db::create --db-name 'app_dev_check_migration' dev
            The status should equal 3
            The stdout should be blank
            The stderr should include 'app_dev_check_migration'
        End

        It 'returns 0 when --db-name database is created successfully'
            docker::db::exec_psql() { :; }

            When call wrapper::db::create --db-name 'my_custom_db' dev
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'returns 4 when --db-name database already exists without --allow-no-creation'
            docker::db::exec_psql() { [[ "$*" == *'SELECT 1'* ]] && printf '1\n' || :; }

            When call wrapper::db::create --db-name 'my_custom_db' dev
            The status should equal 4
            The stdout should be blank
            The stderr should be blank
        End

        It 'returns 0 when --db-name used with --allow-no-creation and database already exists'
            docker::db::exec_psql() { [[ "$*" == *'SELECT 1'* ]] && printf '1\n' || :; }

            When call wrapper::db::create --allow-no-creation --db-name 'my_custom_db' dev
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'returns 1 when --db-name is missing its value'
            When call wrapper::db::create --db-name
            The status should equal 1
            The stderr should include '--db-name requires a value'
        End

        It 'returns E_ARGS when an unknown option is provided'
            docker::db::exec_psql() { printf 'docker::db::exec_psql should not be called\n'; return 1; }

            When call wrapper::db::create --unknown-option dev
            The status should equal "${E_ARGS}"
            The stdout should be blank
            The stderr should equal 'db::create: error: unknown option: --unknown-option'
        End

    End

End
