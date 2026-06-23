Describe '.githooks/pre-push'
    TEST_FLAG=true
    Include .githooks/pre-push

    # ==========================================================================
    # githooks::pre_push::run_phpstan
    # ==========================================================================
    Describe 'githooks::pre_push::run_phpstan'

        It 'returns 0 and prints success when phpstan passes'
            make() { :; }
            output::print_pending() { printf 'pending: %s\n' "$1"; }
            output::print_error() { :; }
            output::print_success() { printf 'success: %s\n' "$1"; }

            When call githooks::pre_push::run_phpstan
            The status should be success
            The stdout should include 'pending: running phpstan'
            The stdout should include 'success: phpstan'
            The stderr should be blank
        End

        It 'returns E_PRE_PUSH_PHPSTAN and prints error when phpstan fails'
            make() { printf 'phpstan failed output\n'; return 1; }
            output::print_pending() { printf 'pending: %s\n' "$1"; }
            output::print_error() { printf 'error: %s | %s | %s\n' "$1" "$2" "$3"; }
            output::print_success() { :; }

            When call githooks::pre_push::run_phpstan
            The status should equal "${E_PRE_PUSH_PHPSTAN}"
            The stdout should include 'pending: running phpstan'
            The stdout should include 'error: running phpstan'
            The stdout should include 'fix phpstan analytic report'
            The stdout should include 'phpstan failed output'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # githooks::pre_push::run_coverage_php
    # ==========================================================================
    Describe 'githooks::pre_push::run_coverage_php'

        It 'returns 0 and prints success when php coverage passes'
            make() { :; }
            output::print_pending() { printf 'pending: %s\n' "$1"; }
            output::print_error() { :; }
            output::print_success() { printf 'success: %s\n' "$1"; }

            When call githooks::pre_push::run_coverage_php
            The status should be success
            The stdout should include 'pending: running php code coverage'
            The stdout should include 'success: php code coverage'
            The stderr should be blank
        End

        It 'returns E_PRE_PUSH_COVERAGE_PHP and prints error when php coverage fails'
            make() { printf 'coverage failed output\n'; return 1; }
            output::print_pending() { printf 'pending: %s\n' "$1"; }
            output::print_error() { printf 'error: %s | %s | %s\n' "$1" "$2" "$3"; }
            output::print_success() { :; }

            When call githooks::pre_push::run_coverage_php
            The status should equal "${E_PRE_PUSH_COVERAGE_PHP}"
            The stdout should include 'pending: running php code coverage'
            The stdout should include 'error: running php code coverage'
            The stdout should include 'fix php coverage report'
            The stdout should include 'coverage failed output'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # githooks::pre_push::run_test_php_functional
    # ==========================================================================
    Describe 'githooks::pre_push::run_test_php_functional'

        It 'returns 0 and prints success when php functional tests pass'
            make() { :; }
            output::print_pending() { printf 'pending: %s\n' "$1"; }
            output::print_error() { :; }
            output::print_success() { printf 'success: %s\n' "$1"; }

            When call githooks::pre_push::run_test_php_functional
            The status should be success
            The stdout should include 'pending: running php functional tests'
            The stdout should include 'success: php functional tests'
            The stderr should be blank
        End

        It 'returns E_PRE_PUSH_TEST_PHP_FUNCTIONAL and prints error when php functional tests fail'
            make() { printf 'functional tests failed output\n'; return 1; }
            output::print_pending() { printf 'pending: %s\n' "$1"; }
            output::print_error() { printf 'error: %s | %s | %s\n' "$1" "$2" "$3"; }
            output::print_success() { :; }

            When call githooks::pre_push::run_test_php_functional
            The status should equal "${E_PRE_PUSH_TEST_PHP_FUNCTIONAL}"
            The stdout should include 'pending: running php functional tests'
            The stdout should include 'error: running php functional tests'
            The stdout should include 'fix php functional test report'
            The stdout should include 'functional tests failed output'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # githooks::pre_push::validate_database_migrations
    # ==========================================================================
    Describe 'githooks::pre_push::validate_database_migrations'

        It 'returns 0 and prints success when database migration validation passes'
            db::migrations::validate() { :; }
            output::print_pending() { printf 'pending: %s\n' "$1"; }
            output::print_error() { :; }
            output::print_success() { printf 'success: %s\n' "$1"; }

            When call githooks::pre_push::validate_database_migrations
            The status should be success
            The stdout should include 'pending: validating database migrations'
            The stdout should include 'success: database migrations'
            The stderr should be blank
        End

        It 'returns E_PRE_PUSH_MIGRATIONS_VALIDATE and prints error when database migration validation fails'
            db::migrations::validate() { printf 'migration validation failed output\n'; return 1; }
            output::print_pending() { printf 'pending: %s\n' "$1"; }
            output::print_error() { printf 'error: %s | %s | %s\n' "$1" "$2" "$3"; }
            output::print_success() { :; }

            When call githooks::pre_push::validate_database_migrations
            The status should equal "${E_PRE_PUSH_MIGRATIONS_VALIDATE}"
            The stdout should include 'pending: validating database migrations'
            The stdout should include 'error: validating database migrations'
            The stdout should include 'fix migration validation report'
            The stdout should include 'migration validation failed output'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # githooks::pre_push::main
    # ==========================================================================
    Describe 'githooks::pre_push::main'

        output::cleanup() { :; }
        output::print_stage() { printf 'stage: %s %s\n' "$1" "$2"; }
        githooks::pre_push::run_phpstan() { :; }
        githooks::pre_push::run_coverage_php() { :; }
        githooks::pre_push::run_test_php_functional() { :; }
        githooks::pre_push::validate_database_migrations() { :; }

        It 'returns 0 when all pre-push checks pass'

            When call githooks::pre_push::main
            The status should be success
            The stdout should include 'stage: 🚀 Running pre-push checks'
            The stderr should be blank
        End

        It 'returns E_PRE_PUSH_PHPSTAN when only phpstan fails'
            githooks::pre_push::run_phpstan() { return "${E_PRE_PUSH_PHPSTAN}"; }

            When call githooks::pre_push::main
            The status should equal "${E_PRE_PUSH_PHPSTAN}"
            The stdout should include 'stage: 🚀 Running pre-push checks'
            The stderr should be blank
        End

        It 'returns E_PRE_PUSH_TEST_PHP_FUNCTIONAL when only php functional tests fail'
            githooks::pre_push::run_test_php_functional() { return "${E_PRE_PUSH_TEST_PHP_FUNCTIONAL}"; }

            When call githooks::pre_push::main
            The status should equal "${E_PRE_PUSH_TEST_PHP_FUNCTIONAL}"
            The stdout should include 'stage: 🚀 Running pre-push checks'
            The stderr should be blank
        End

        It 'returns E_PRE_PUSH_MIGRATIONS_VALIDATE when only database migration validation fails'
            githooks::pre_push::validate_database_migrations() { return "${E_PRE_PUSH_MIGRATIONS_VALIDATE}"; }

            When call githooks::pre_push::main
            The status should equal "${E_PRE_PUSH_MIGRATIONS_VALIDATE}"
            The stdout should include 'stage: 🚀 Running pre-push checks'
            The stderr should be blank
        End

        It 'returns bitwise OR of all failing checks'
            githooks::pre_push::run_phpstan() { return "${E_PRE_PUSH_PHPSTAN}"; }
            githooks::pre_push::run_coverage_php() { return "${E_PRE_PUSH_COVERAGE_PHP}"; }
            githooks::pre_push::run_test_php_functional() { return "${E_PRE_PUSH_TEST_PHP_FUNCTIONAL}"; }
            githooks::pre_push::validate_database_migrations() { return "${E_PRE_PUSH_MIGRATIONS_VALIDATE}"; }

            When call githooks::pre_push::main
            The status should equal "$(( E_PRE_PUSH_PHPSTAN | E_PRE_PUSH_COVERAGE_PHP | E_PRE_PUSH_TEST_PHP_FUNCTIONAL | E_PRE_PUSH_MIGRATIONS_VALIDATE ))"
            The stdout should include 'stage: 🚀 Running pre-push checks'
            The stderr should be blank
        End

        It 'continues running remaining checks after phpstan fails'
            githooks::pre_push::run_phpstan() {
                printf 'phpstan called\n'

                return "${E_PRE_PUSH_PHPSTAN}"
            }
            githooks::pre_push::run_coverage_php() { printf 'coverage called\n'; }
            githooks::pre_push::run_test_php_functional() { printf 'functional called\n'; }
            githooks::pre_push::validate_database_migrations() { printf 'migrations called\n'; }

            When call githooks::pre_push::main
            The status should equal "${E_PRE_PUSH_PHPSTAN}"
            The stdout should include 'phpstan called'
            The stdout should include 'coverage called'
            The stdout should include 'functional called'
            The stdout should include 'migrations called'
            The stderr should be blank
        End

    End

End
