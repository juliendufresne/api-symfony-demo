# shellcheck shell=bash
Describe 'bin/db-create'
    TEST_FLAG=true
    Include bin/db-create

    # ==========================================================================
    # db::create::main
    # ==========================================================================
    Describe 'db::create::main'

        It 'calls db::create'
            db::create() { printf 'db::create called\n'; }

            When call db::create::main
            The status should be success
            The stdout should equal 'db::create called'
            The stderr should be blank
        End
    End
End
