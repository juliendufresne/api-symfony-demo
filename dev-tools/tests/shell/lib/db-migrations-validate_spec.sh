Describe 'dev-tools/lib/db-migrations-validate.sh'
    TEST_FLAG=true
    Include lib/db-migrations-validate.sh

    # ==========================================================================
    # db::migrations::validate::read_git_target_branch
    # ==========================================================================
    Describe 'db::migrations::validate::read_git_target_branch'

        wrapper::db::migrations::validate::read_git_target_branch() {
            local -i exit_status
            local real_project_root
            local tmp_dir

            tmp_dir="$(mktemp -d -t shellspec-check-migrations.XXXXXXXXXX)"
            real_project_root="${PROJECT_ROOT:-}"
            PROJECT_ROOT="${tmp_dir}"

            # run scripts passed in argument (env creation)
            "$@"

            db::migrations::validate::read_git_target_branch "$@"
            exit_status=$?

            rm -r "${tmp_dir}"
            PROJECT_ROOT="${real_project_root}"

            return "${exit_status}"
        }

        It 'returns main when neither .env nor .env.local exists'
            When call wrapper::db::migrations::validate::read_git_target_branch
            The status should be success
            The stdout should equal 'main'
            The stderr should be blank
        End

        It 'reads GIT_TARGET_BRANCH from .env'
            write_env() { printf 'GIT_TARGET_BRANCH=develop\n' > "${PROJECT_ROOT}/.env"; }

            When call wrapper::db::migrations::validate::read_git_target_branch write_env
            The status should be success
            The stdout should equal 'develop'
            The stderr should be blank
        End

        It 'returns main when .env does not contain GIT_TARGET_BRANCH'
            write_env() { touch "${PROJECT_ROOT}/.env"; }
            When call wrapper::db::migrations::validate::read_git_target_branch write_env
            The status should be success
            The stdout should equal 'main'
            The stderr should be blank
        End

        It 'overrides .env value with .env.local'
            write_env() {
                printf 'GIT_TARGET_BRANCH=develop\n' > "${PROJECT_ROOT}/.env"
                printf 'GIT_TARGET_BRANCH=staging\n' > "${PROJECT_ROOT}/.env.local"
            }

            When call wrapper::db::migrations::validate::read_git_target_branch write_env
            The status should be success
            The stdout should equal 'staging'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # db::migrations::validate::resolve_ref
    # ==========================================================================
    Describe 'db::migrations::validate::resolve_ref'

        It 'returns the local branch name when it exists'
            git() {
                case "$*" in
                    *'rev-parse'*'main'*) return 0 ;;
                    *) return 1 ;;
                esac
            }

            When call db::migrations::validate::resolve_ref 'main'
            The status should be success
            The stdout should equal 'main'
            The stderr should be blank
        End

        It 'returns origin/main when the local branch does not exist but the remote does'
            git() {
                case "$*" in
                    *'origin/main'*) return 0 ;;
                    *'rev-parse'*) return 1 ;;
                    *) return 1 ;;
                esac
            }

            When call db::migrations::validate::resolve_ref 'main'
            The status should be success
            The stdout should equal 'origin/main'
            The stderr should be blank
        End

        It 'returns the name unchanged when neither local nor remote exists'
            git() { return 1; }

            When call db::migrations::validate::resolve_ref 'main'
            The status should be success
            The stdout should equal 'main'
            The stderr should be blank
        End

        It 'does not prepend origin/ when name already contains a slash'
            git() {
                case "$*" in
                    *'rev-parse'*'origin/main'*) return 0 ;;
                    *) return 1 ;;
                esac
            }

            When call db::migrations::validate::resolve_ref 'origin/main'
            The status should be success
            The stdout should equal 'origin/main'
            The stderr should be blank
        End

        It 'returns the slashed name unchanged when it does not exist'
            git() { return 1; }

            When call db::migrations::validate::resolve_ref 'origin/main'
            The status should be success
            The stdout should equal 'origin/main'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # db::migrations::validate::get_migration_class
    # ==========================================================================
    Describe 'db::migrations::validate::get_migration_class'

        It 'converts a migration file path to its FQCN'
            When call db::migrations::validate::get_migration_class 'migrations/Version19700101000000.php'
            The status should be success
            The stdout should equal 'DoctrineMigrations\Version19700101000000'
            The stderr should be blank
        End

        It 'handles a migration with a different timestamp'
            When call db::migrations::validate::get_migration_class 'migrations/Version20991231235959.php'
            The status should be success
            The stdout should equal 'DoctrineMigrations\Version20991231235959'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # db::migrations::validate::build_database_url
    # ==========================================================================
    Describe 'db::migrations::validate::build_database_url'
        DATABASE_URL=''
        wrapper::db::migrations::validate::build_database_url() {
            local -i exit_status
            local real_project_root
            local tmp_dir

            tmp_dir="$(mktemp -d -t shellspec-check-migrations.XXXXXXXXXX)"
            real_project_root="${PROJECT_ROOT:-}"
            PROJECT_ROOT="${tmp_dir}"

            # run scripts passed in argument (env creation)
            "$@"

            DATABASE_URL="$(db::migrations::validate::build_database_url 'database_name')"
            exit_status=$?

            rm -r "${tmp_dir}"
            PROJECT_ROOT="${real_project_root}"

            return "${exit_status}"
        }

        It 'fails when it can not find DB_ROLE_ADMIN in any dotenv files'
            When call wrapper::db::migrations::validate::build_database_url
            The status should equal 2
            The stdout should be blank
            The stderr should equal 'check-migrations: error: could not retrieve DB_ROLE_ADMIN from ops/docker/.env files'
        End

        It 'fails when it can not find DB_ROLE_ADMIN_PASSWORD in any dotenv files'
            write_env() {
                mkdir -p "${PROJECT_ROOT}/ops/docker"
                printf 'DB_ROLE_ADMIN=admin\n' > "${PROJECT_ROOT}/ops/docker/.env"
            }

            When call wrapper::db::migrations::validate::build_database_url write_env
            The status should equal 2
            The stdout should be blank
            The stderr should equal 'check-migrations: error: could not retrieve DB_ROLE_ADMIN_PASSWORD from ops/docker/.env files'
        End

        It 'prints the connection url when all parameters are known'
            write_env() {
                mkdir -p "${PROJECT_ROOT}/ops/docker"
                printf 'DB_ROLE_ADMIN=admin\nDB_ROLE_ADMIN_PASSWORD=pass\n' > "${PROJECT_ROOT}/ops/docker/.env"
            }

            When call wrapper::db::migrations::validate::build_database_url write_env
            The status should be success
            The variable DATABASE_URL should equal 'postgresql://admin:pass@db:5432/database_name?serverVersion=18&charset=utf8'
            The stdout should be blank
            The stderr should be blank
        End

        It 'uses variables define in .env.local if they exists'
            write_env() {
                mkdir -p "${PROJECT_ROOT}/ops/docker"
                printf 'DB_ROLE_ADMIN=admin\nDB_ROLE_ADMIN_PASSWORD=pass\n' > "${PROJECT_ROOT}/ops/docker/.env"
                printf 'DB_ROLE_ADMIN=admin_local\nDB_ROLE_ADMIN_PASSWORD=pass_local\n' > "${PROJECT_ROOT}/ops/docker/.env.local"
            }

            When call wrapper::db::migrations::validate::build_database_url write_env
            The status should be success
            The variable DATABASE_URL should equal 'postgresql://admin_local:pass_local@db:5432/database_name?serverVersion=18&charset=utf8'
            The stdout should be blank
            The stderr should be blank
        End

    End

    # ==========================================================================
    # db::migrations::validate::list_migrations_at_ref
    # ==========================================================================
    Describe 'db::migrations::validate::list_migrations_at_ref'

        wrapper::db::migrations::validate::list_migrations_at_ref() {
            local -i exit_status
            local real_project_root
            local tmp_dir

            tmp_dir="$(mktemp -d -t shellspec-check-migrations.XXXXXXXXXX)"
            real_project_root="${PROJECT_ROOT:-}"
            PROJECT_ROOT="${tmp_dir}"

            db::migrations::validate::list_migrations_at_ref "$@"
            exit_status=$?

            rm -r "${tmp_dir}"
            PROJECT_ROOT="${real_project_root}"

            return "${exit_status}"
        }

        It 'returns a sorted list of migration files for the given ref'
            git() {
                case "$*" in
                    *ls-tree*) printf 'migrations/Version19700101000000.php\nmigrations/Version19700114000000.php\n' ;;
                    *) : ;;
                esac
            }

            When call wrapper::db::migrations::validate::list_migrations_at_ref 'main'
            The status should be success
            The line 1 of stdout should equal 'migrations/Version19700101000000.php'
            The line 2 of stdout should equal 'migrations/Version19700114000000.php'
            The stderr should be blank
        End

        It 'returns empty when the ref has no migrations'
            git() { :; }

            When call wrapper::db::migrations::validate::list_migrations_at_ref 'main'
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

    End

    # ==========================================================================
    # db::migrations::validate::list_new_migrations
    # ==========================================================================
    Describe 'db::migrations::validate::list_new_migrations'

        It 'returns migrations present in HEAD but not in the target branch'
            db::migrations::validate::list_migrations_at_ref() {
                case "$1" in
                    HEAD) printf 'migrations/Version19700101000000.php\nmigrations/Version19700114000000.php\n' ;;
                    *) printf 'migrations/Version19700114000000.php\n' ;;
                esac
            }

            When call db::migrations::validate::list_new_migrations 'main'
            The status should be success
            The stdout should equal 'migrations/Version19700101000000.php'
            The stderr should be blank
        End

        It 'returns empty when HEAD and target branch have identical migrations'
            db::migrations::validate::list_migrations_at_ref() {
                printf 'migrations/Version19700114000000.php\n'
            }

            When call db::migrations::validate::list_new_migrations 'main'
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

    End
    # ==========================================================================
    # db::migrations::validate::bootstrap
    # ==========================================================================
    Describe 'db::migrations::validate::bootstrap'

        It 'returns E_MIGRATION_PREPARE and prints error when db::create fails'
            db::create() { return 1; }
            output::print_pending() { :; }
            output::print_error() { printf 'error: %s\n' "$1"; }
            output::print_success() { :; }
            db::migrations::validate::drop_database() { :; }

            When call db::migrations::validate::bootstrap \
                'app_dev_check_migration' \
                'postgresql://admin:pass@db:5432/app_dev_check_migration?serverVersion=18&charset=utf8' \
                'main'
            The status should equal 3
            The stdout should include 'error: creating database app_dev_check_migration'
            The stderr should be blank
        End

        It 'drops the db and returns E_MIGRATION_PREPARE when db::roles::setup fails'
            db::create() { :; }
            db::roles::setup() { return 1; }
            output::print_pending() { :; }
            output::print_success() { :; }
            output::print_error() { printf 'error: %s\n' "$1"; }
            db::migrations::validate::drop_database() { printf 'drop called\n'; }

            When call db::migrations::validate::bootstrap \
                'app_dev_check_migration' \
                'postgresql://admin:pass@db:5432/app_dev_check_migration?serverVersion=18&charset=utf8' \
                'main'
            The status should equal 3
            The stdout should include 'error: setting up roles and schema'
            The stdout should include 'drop called'
            The stderr should be blank
        End

        It 'drops the db and returns E_MIGRATION_PREPARE when run_target_branch_migrations fails'
            db::create() { :; }
            db::roles::setup() { :; }
            db::migrations::validate::run_target_branch_migrations() { return 1; }
            output::print_pending() { :; }
            output::print_success() { :; }
            output::print_error() { printf 'error: %s\n' "$1"; }
            db::migrations::validate::drop_database() { printf 'drop called\n'; }

            When call db::migrations::validate::bootstrap \
                'app_dev_check_migration' \
                'postgresql://admin:pass@db:5432/app_dev_check_migration?serverVersion=18&charset=utf8' \
                'main'
            The status should equal 3
            The stdout should include 'error: running main migrations'
            The stdout should include 'drop called'
            The stderr should be blank
        End

        It 'returns 0 and prints success for all three steps'
            db::create() { :; }
            db::roles::setup() { :; }
            db::migrations::validate::run_target_branch_migrations() { :; }
            output::print_pending() { :; }
            output::print_error() { :; }
            output::print_success() { printf 'success: %s\n' "$1"; }
            db::migrations::validate::drop_database() { :; }

            When call db::migrations::validate::bootstrap \
                'app_dev_check_migration' \
                'postgresql://admin:pass@db:5432/app_dev_check_migration?serverVersion=18&charset=utf8' \
                'main'
            The status should be success
            The stdout should include 'success: creating database app_dev_check_migration'
            The stdout should include 'success: setting up roles and schema'
            The stdout should include 'success: running main migrations'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # db::migrations::validate::dump_schema
    # ==========================================================================
    Describe 'db::migrations::validate::dump_schema'

        wrapper::db::migrations::validate::dump_schema() {
            local dump_dir
            local -i exit_status
            local real_project_root
            local tmp_dir

            tmp_dir="$(mktemp -d -t shellspec-check-migrations.XXXXXXXXXX)"
            dump_dir="$(mktemp -d -t shellspec-check-migrations-dump.XXXXXXXXXX)"
            real_project_root="${PROJECT_ROOT:-}"
            PROJECT_ROOT="${tmp_dir}"

            db::migrations::validate::dump_schema 'app_dev_check_migration' "${dump_dir}/schema.sql"
            exit_status=$?

            cat "${dump_dir}/schema.sql" 2>/dev/null || true
            rm -rf "${tmp_dir}" "${dump_dir}"
            PROJECT_ROOT="${real_project_root}"

            return "${exit_status}"
        }

        It 'calls docker compose exec with pg_dump arguments'
            docker() { printf 'called: %s\n' "$*"; }

            When call wrapper::db::migrations::validate::dump_schema
            The status should be success
            The stdout should include 'exec'
            The stdout should include 'pg_dump'
            The stdout should include 'app_dev_check_migration'
            The stderr should be blank
        End

        It 'filters out restrict and unrestrict lines from pg_dump output'
            docker() {
                printf 'CREATE TABLE foo ();\n'
                printf '\\restrict randomstring\n'
                printf '\\unrestrict randomstring\n'
                printf 'CREATE INDEX idx_foo ON foo (id);\n'
            }

            When call wrapper::db::migrations::validate::dump_schema
            The status should be success
            The stdout should include 'CREATE TABLE foo'
            The stdout should include 'CREATE INDEX'
            The stdout should not include 'restrict'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # db::migrations::validate::drop_database
    # ==========================================================================
    Describe 'db::migrations::validate::drop_database'
        docker::db::exec_psql() { printf '%s' "$*"; }

        It 'runs psql to drop the database'
            When call db::migrations::validate::drop_database 'database_name'
            The status should be success
            The stdout should equal '--db-name postgres DROP DATABASE IF EXISTS database_name'
            The stderr should be blank
        End

        It 'does not fail even if the query fails'
            docker::db::exec_psql() { printf 'error' >&2; }

            When call db::migrations::validate::drop_database 'database_name'
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

    End

    # ==========================================================================
    # db::migrations::validate::cleanup
    # ==========================================================================
    Describe 'db::migrations::validate::cleanup'

        It 'calls drop_database with the given database name'
            db::migrations::validate::drop_database() { printf 'drop: %s\n' "$1"; }

            When call db::migrations::validate::cleanup 'app_dev_check_migration'
            The status should be success
            The stdout should equal 'drop: app_dev_check_migration'
            The stderr should be blank
        End

        It 'removes extra files passed as arguments'
            db::migrations::validate::drop_database() { :; }

            wrapper::cleanup_with_files() {
                local tmp_file1
                local tmp_file2

                tmp_file1="$(mktemp)"
                tmp_file2="$(mktemp)"

                db::migrations::validate::cleanup 'app_dev_check_migration' "${tmp_file1}" "${tmp_file2}"

                if [[ ! -f "${tmp_file1}" ]] && [[ ! -f "${tmp_file2}" ]]
                then
                    printf 'files removed\n'
                fi
            }

            When call wrapper::cleanup_with_files
            The status should be success
            The stdout should equal 'files removed'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # db::migrations::validate::run_migration
    # ==========================================================================
    Describe 'db::migrations::validate::run_migration'

        wrapper::db::migrations::validate::run_migration() {
            local -i exit_status
            local real_project_root
            local tmp_dir

            tmp_dir="$(mktemp -d -t shellspec-check-migrations.XXXXXXXXXX)"
            real_project_root="${PROJECT_ROOT:-}"
            PROJECT_ROOT="${tmp_dir}"

            db::migrations::validate::run_migration \
                'postgresql://admin:pass@db:5432/app_dev_check_migration?serverVersion=18&charset=utf8' \
                '--up' \
                'DoctrineMigrations\Version19700114000000'
            exit_status=$?

            rm -r "${tmp_dir}"
            PROJECT_ROOT="${real_project_root}"

            return "${exit_status}"
        }

        It 'calls docker compose exec with doctrine migration arguments'
            docker() { printf 'called: %s\n' "$*"; }

            When call wrapper::db::migrations::validate::run_migration
            The status should be success
            The stdout should include 'exec'
            The stdout should include 'doctrine:migrations:execute'
            The stdout should include '--up'
            The stdout should include 'DoctrineMigrations\Version19700114000000'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # db::migrations::validate::run_target_branch_migrations
    # ==========================================================================
    Describe 'db::migrations::validate::run_target_branch_migrations'

        It 'does not call run_migration when no migrations are found on the target branch'
            db::migrations::validate::list_migrations_at_ref() { :; }
            db::migrations::validate::run_migration() { printf 'run_migration called\n'; }

            When call db::migrations::validate::run_target_branch_migrations \
                'postgresql://admin:pass@db:5432/app_dev_check_migration?serverVersion=18&charset=utf8' \
                'main'
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'calls run_migration --up for each migration returned by list_migrations_at_ref'
            db::migrations::validate::list_migrations_at_ref() {
                printf 'migrations/Version19700114000000.php\nmigrations/Version19700101000000.php\n'
            }
            db::migrations::validate::run_migration() { printf 'run: %s %s\n' "$2" "$3"; }

            When call db::migrations::validate::run_target_branch_migrations \
                'postgresql://admin:pass@db:5432/app_dev_check_migration?serverVersion=18&charset=utf8' \
                'main'
            The status should be success
            The stdout should include '--up DoctrineMigrations\Version19700114000000'
            The stdout should include '--up DoctrineMigrations\Version19700101000000'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # db::migrations::validate::check_single_migration
    # ==========================================================================
    Describe 'db::migrations::validate::check_single_migration'

        wrapper::db::migrations::validate::check_single_migration() {
            local dump_dir
            local -i exit_status
            local real_project_root
            local tmp_dir

            tmp_dir="$(mktemp -d -t shellspec-check-migrations.XXXXXXXXXX)"
            dump_dir="$(mktemp -d -t shellspec-check-migrations-dump.XXXXXXXXXX)"
            real_project_root="${PROJECT_ROOT:-}"
            PROJECT_ROOT="${tmp_dir}"

            db::migrations::validate::check_single_migration 'postgresql://admin:pass@db:5432/database_name?serverVersion=18&charset=utf8' \
                'app_dev_check_migration' 'migrations/Version19700114000000.php' "${dump_dir}" "$@"
            exit_status=$?

            rm -r "${tmp_dir}"
            rmdir "${dump_dir}" 2>/dev/null || rm -rf "${dump_dir}"
            PROJECT_ROOT="${real_project_root}"

            return "${exit_status}"
        }

        It 'returns E_MIGRATION_UP when the initial dump_schema fails'
            db::migrations::validate::dump_schema() { return 1; }
            db::migrations::validate::run_migration() { :; }
            db::migrations::validate::cleanup() { :; }
            output::print_pending() { :; }
            output::print_error() { printf '%s: %s\n' "$1" "$2"; }
            output::print_success() { :; }

            When call wrapper::db::migrations::validate::check_single_migration
            The status should equal 4
            The stdout should include 'pg_dump failed'
            The stderr should be blank
        End

        It 'returns E_MIGRATION_UP when --up fails'
            db::migrations::validate::dump_schema() { :; }
            db::migrations::validate::run_migration() {
                if [[ "$2" == '--up' ]]
                then
                    printf 'up error output\n'

                    return 1
                fi

                return 0
            }
            db::migrations::validate::cleanup() { :; }
            output::print_pending() { :; }
            output::print_error() { printf '%s: %s\n' "$1" "$2"; printf '%s\n' "${3:-}"; }
            output::print_success() { :; }

            When call wrapper::db::migrations::validate::check_single_migration
            The status should equal 4
            The stdout should include '--up failed'
            The stdout should include 'DoctrineMigrations\Version19700114000000'
            The stdout should include 'up error output'
            The stderr should be blank
        End

        It 'returns E_MIGRATION_DOWN when --down fails'
            db::migrations::validate::dump_schema() { :; }
            db::migrations::validate::run_migration() {
                if [[ "$2" == '--down' ]]
                then
                    printf 'down error output\n'

                    return 1
                fi

                return 0
            }
            db::migrations::validate::cleanup() { :; }
            output::print_pending() { :; }
            output::print_error() { printf '%s: %s\n' "$1" "$2"; printf '%s\n' "${3:-}"; }
            output::print_success() { :; }

            When call wrapper::db::migrations::validate::check_single_migration
            The status should equal 5
            The stdout should include '--down failed'
            The stdout should include 'DoctrineMigrations\Version19700114000000'
            The stdout should include 'down error output'
            The stderr should be blank
        End

        It 'returns E_DIFF_FAILED when the post-down dump_schema fails'
            db::migrations::validate::dump_schema() {
                if [[ "$*" == *after* ]]
                then
                    return 1
                fi

                printf 'schema\n' > "$2"
            }
            db::migrations::validate::run_migration() { :; }
            db::migrations::validate::cleanup() { :; }
            output::print_pending() { :; }
            output::print_error() { printf '%s: %s\n' "$1" "$2"; }
            output::print_success() { :; }

            When call wrapper::db::migrations::validate::check_single_migration
            The status should equal 6
            The stdout should include 'pg_dump (after down) failed'
            The stderr should be blank
        End

        It 'returns E_DIFF_FAILED when schema dumps differ'
            db::migrations::validate::dump_schema() {
                case "$*" in
                    *before*)
                        printf 'before content\n' > "$2"
                        ;;
                    *after*)
                        printf 'after content\n' > "$2"
                        ;;
                    *)
                        ;;
                esac
            }
            db::migrations::validate::run_migration() { :; }
            db::migrations::validate::cleanup() { :; }
            output::print_pending() { :; }
            output::print_error() { printf '%s: %s\n' "$1" "$2"; }
            output::print_success() { :; }

            When call wrapper::db::migrations::validate::check_single_migration
            The status should equal 6
            The stdout should include 'schema mismatch'
            The stdout should include 'DoctrineMigrations\Version19700114000000'
            The stderr should be blank
        End

        It 'returns E_MIGRATION_UP when re-applying --up fails'
            db::migrations::validate::dump_schema() { printf 'identical schema\n' > "$2"; }
            db::migrations::validate::run_migration() {
                if [[ "$2" == '--up' ]]
                then
                    if [[ "$*" == *'reapply up'* ]]
                    then
                        printf 're-apply error\n'

                        return 1
                    fi
                fi

                return 0
            }
            db::migrations::validate::cleanup() { :; }
            output::print_pending() { :; }
            output::print_error() { printf '%s: %s\n' "$1" "$2"; }
            output::print_success() { :; }

            When call wrapper::db::migrations::validate::check_single_migration
            The status should equal 4
            The stdout should include 're-applying --up failed'
            The stderr should be blank
        End

        It 'returns 0 when dumps are identical and migration is reversible'
            db::migrations::validate::dump_schema() { printf 'identical schema\n' > "$2"; }
            db::migrations::validate::run_migration() { :; }
            db::migrations::validate::cleanup() { :; }
            output::print_pending() { :; }
            output::print_error() { :; }
            output::print_success() { printf 'success: %s\n' "$1"; }

            When call wrapper::db::migrations::validate::check_single_migration
            The status should be success
            The stdout should include 'success: Version19700114000000'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # db::migrations::validate
    # ==========================================================================
    Describe 'db::migrations::validate'

        wrapper::db::migrations::validate() {
            local -i exit_status
            local real_project_root
            local tmp_dir

            tmp_dir="$(mktemp -d -t shellspec-check-migrations.XXXXXXXXXX)"
            real_project_root="${PROJECT_ROOT:-}"
            PROJECT_ROOT="${tmp_dir}"
            mkdir -p "${tmp_dir}/ops/docker"
            printf 'DB_NAME=app_dev\n' > "${tmp_dir}/ops/docker/.env"

            db::migrations::validate "$@"
            exit_status=$?

            rm -r "${tmp_dir}"
            PROJECT_ROOT="${real_project_root}"

            return "${exit_status}"
        }

        It 'exits 0 with nothing-to-check message when current branch is main'
            git() { printf 'main\n'; }
            output::print_success() { printf 'success: %s\n' "$1"; }
            output::print_error() { :; }

            When call db::migrations::validate
            The status should be success
            The stdout should include 'nothing to check'
            The stdout should include 'main'
            The stderr should be blank
        End

        It 'exits E_CONFIG_ERROR when current branch equals GIT_TARGET_BRANCH'
            db::migrations::validate::read_git_target_branch() { printf 'feature/foo\n'; }
            git() { printf 'feature/foo\n'; }
            output::print_error() { printf 'error: %s %s\n' "$1" "$2"; }
            output::print_success() { :; }

            When call db::migrations::validate
            The status should equal 2
            The stdout should include 'same as GIT_TARGET_BRANCH'
            The stderr should be blank
        End

        It 'exits E_CONFIG_ERROR when GIT_TARGET_BRANCH is not an ancestor'
            db::migrations::validate::read_git_target_branch() { printf 'main\n'; }
            git() {
                case "$*" in
                    *rev-parse*) printf 'feature/foo\n' ;;
                    *merge-base*) return 1 ;;
                    *) :;;
                esac
            }
            output::print_error() { printf 'error: %s %s\n' "$1" "$2"; }
            output::print_success() { :; }

            When call db::migrations::validate
            The status should equal 2
            The stdout should include 'not an ancestor'
            The stderr should be blank
        End

        It 'exits 0 with nothing-to-check message when no new migrations exist'
            db::migrations::validate::read_git_target_branch() { printf 'main\n'; }
            git() {
                case "$*" in
                    *rev-parse*) printf 'feature/foo\n' ;;
                    *merge-base*) return 0 ;;
                    *ls-tree*HEAD*)
                        printf 'migrations/Version19700114000000.php\n'
                        ;;
                    *ls-tree*)
                        printf 'migrations/Version19700114000000.php\n'
                        ;;
                    *) :;;
                esac
            }
            output::print_success() { printf 'success: %s\n' "$1"; }
            output::print_error() { :; }

            When call db::migrations::validate
            The status should be success
            The stdout should include 'nothing to check'
            The stderr should be blank
        End

        It 'exits E_CONFIG_ERROR when resolve_db_name fails and new migrations exist'
            db::migrations::validate::read_git_target_branch() { printf 'main\n'; }
            db::migrations::validate::list_new_migrations() {
                printf 'migrations/Version19700114000000.php\n'
            }
            docker::db::resolve_db_name() {
                return 2
            }
            git() {
                case "$*" in
                    *rev-parse*) printf 'feature/foo\n' ;;
                    *merge-base*) return 0 ;;
                    *) :;;
                esac
            }
            output::print_error() { printf 'error: %s\n' "$1"; }
            output::print_success() { :; }
            output::print_stage() { :; }

            When call wrapper::db::migrations::validate
            The status should equal 2
            The stdout should include 'error: resolving database name'
            The stderr should be blank
        End

        It 'propagates check_single_migration failure'
            db::migrations::validate::read_git_target_branch() { printf 'main\n'; }
            db::migrations::validate::list_new_migrations() {
                printf 'migrations/Version19700101000000.php\n'
            }
            docker::db::resolve_db_name() { printf 'app_dev'; }
            db::migrations::validate::build_database_url() {
                printf 'postgresql://admin:pass@db:5432/app_dev_check_migration?serverVersion=18&charset=utf8'
            }
            db::migrations::validate::bootstrap() { :; }
            db::migrations::validate::check_single_migration() { return 4; }
            db::migrations::validate::drop_database() { :; }
            git() {
                case "$*" in
                    *rev-parse*) printf 'feature/foo\n' ;;
                    *merge-base*) return 0 ;;
                    *) :;;
                esac
            }
            output::print_success() { :; }
            output::print_stage() { :; }

            When call wrapper::db::migrations::validate
            The status should equal 4
            The stderr should be blank
        End

        It 'succeeds on the happy path'
            db::migrations::validate::read_git_target_branch() { printf 'main\n'; }
            db::migrations::validate::list_new_migrations() {
                printf 'migrations/Version19700101000000.php\n'
            }
            docker::db::resolve_db_name() { printf 'app_dev'; }
            db::migrations::validate::build_database_url() {
                printf 'postgresql://admin:pass@db:5432/app_dev_check_migration?serverVersion=18&charset=utf8'
            }
            db::migrations::validate::bootstrap() { :; }
            db::migrations::validate::check_single_migration() { :; }
            db::migrations::validate::drop_database() { :; }
            git() {
                case "$*" in
                    *rev-parse*) printf 'feature/foo\n' ;;
                    *merge-base*) return 0 ;;
                    *) :;;
                esac
            }
            output::print_success() { :; }
            output::print_stage() { :; }

            When call wrapper::db::migrations::validate
            The status should be success
            The stderr should be blank
        End

    End

End
