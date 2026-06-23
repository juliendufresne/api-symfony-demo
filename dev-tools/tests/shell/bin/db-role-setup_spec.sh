# shellcheck shell=bash
Describe 'bin/db-roles-setup'
    TEST_FLAG=true
    Include bin/db-roles-setup

    # ==========================================================================
    # db::roles::setup::main
    # ==========================================================================
    Describe 'db::roles::setup::main'

        It 'calls db::roles::setup'
            db::roles::setup() { printf 'db::roles::setup called\n'; }

            When call db::roles::setup::main
            The status should be success
            The stdout should equal 'db::roles::setup called'
            The stderr should be blank
        End
    End
End
