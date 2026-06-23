Describe 'dev-tools/lib/db-roles-setup.sh'
    TEST_FLAG=true
    Include lib/db-roles-setup.sh

    # ==========================================================================
    # db::roles::setup
    # ==========================================================================
    Describe 'db::roles::setup'

        wrapper::db::roles::setup() {
            local -i exit_status
            local real_project_root
            local tmp_dir

            tmp_dir="$(mktemp -d -t shellspec-db-roles-setup.XXXXXXXXXX)"
            real_project_root="${PROJECT_ROOT:-}"
            PROJECT_ROOT="${tmp_dir}"
            mkdir -p "${tmp_dir}/ops/docker"
            mkdir -p "${tmp_dir}/ops/infra/scripts"
            printf 'POSTGRES_USER=postgres\nDB_NAME=app_dev\nDB_ROLE_ADMIN=admin_role\nDB_ROLE_ADMIN_PASSWORD=secret\nDB_ROLE_APP=app_role\nDB_ROLE_APP_PASSWORD=app_secret\nDB_SCHEMA=app\n' \
                > "${tmp_dir}/ops/docker/.env"
            touch "${tmp_dir}/ops/infra/scripts/db-bootstrap.sql"

            db::roles::setup "$@"
            exit_status=$?

            rm -r "${tmp_dir}"
            PROJECT_ROOT="${real_project_root}"

            return "${exit_status}"
        }

        It 'fails when docker psql fails'
            docker::db::exec_psql() { printf 'psql output\n'; printf 'psql stderr\n' >&2; return 2; }

            When call wrapper::db::roles::setup dev
            The status should equal 2
            The stdout should equal 'psql output'
            The stderr should equal 'psql stderr'
        End

        It 'succeeds for dev'
            docker::db::exec_psql() { :; }

            When call wrapper::db::roles::setup dev
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'succeeds for test'
            docker::db::exec_psql() { :; }

            When call wrapper::db::roles::setup test
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'passes the correct psql variables'
            docker::db::exec_psql() { printf '%s\n' "$*"; return 1; }

            When call wrapper::db::roles::setup dev
            The status should equal 1
            The stdout should include 'admin_user=admin_role'
            The stdout should include 'app_user=app_role'
            The stdout should include 'schema_name=app'
            The stdout should include 'grant_create_db=off'
            The stderr should be blank
        End

        # ── --db-name option ──────────────────────────────────────────────────

        It 'uses --db-name in the exec_psql call instead of resolving from php_env'
            docker::db::exec_psql() { printf '%s\n' "$*"; return 1; }

            When call wrapper::db::roles::setup --db-name 'app_dev_check_migration' dev
            The status should equal 1
            The stdout should include 'app_dev_check_migration'
            The stderr should be blank
        End

        It 'succeeds with --db-name option'
            docker::db::exec_psql() { :; }

            When call wrapper::db::roles::setup --db-name 'app_dev_check_migration' dev
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'returns 1 when --db-name is missing its value'
            When call wrapper::db::roles::setup --db-name
            The status should equal 1
            The stderr should include '--db-name requires a value'
        End

    End

End
