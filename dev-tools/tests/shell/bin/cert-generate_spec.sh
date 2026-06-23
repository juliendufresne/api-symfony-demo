# shellcheck shell=bash
Describe 'bin/cert-generate'
    TEST_FLAG=true
    Include bin/cert-generate

    # ==========================================================================
    # cert::generate::main
    # ==========================================================================
    Describe 'cert::generate::main'

        It 'calls cert::generate'
            cert::generate() { printf 'cert::generate called\n'; }

            When call cert::generate::main
            The status should be success
            The stdout should equal 'cert::generate called'
            The stderr should be blank
        End
    End
End
