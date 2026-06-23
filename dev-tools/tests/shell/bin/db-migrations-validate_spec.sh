# shellcheck shell=bash
Describe 'bin/db-migrations-validate'
    TEST_FLAG=true
    Include bin/db-migrations-validate

    # ==========================================================================
    # db::migrations::validate::main
    # ==========================================================================
    Describe 'db::migrations::validate::main'

        It 'calls db::migrations::validate'
            db::migrations::validate() { printf 'db::migrations::validate called\n'; }

            When call db::migrations::validate::main
            The status should be success
            The stdout should equal 'db::migrations::validate called'
            The stderr should be blank
        End
    End
End
