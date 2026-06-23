# shellcheck shell=bash
Describe 'bin/coverage-diff'
    TEST_FLAG=true
    Include bin/coverage-diff

    # ==========================================================================
    # coverage::diff::main
    # ==========================================================================
    Describe 'coverage::diff::main'

        It 'calls coverage::diff::run'
            coverage::diff::run() { printf 'coverage::diff::run called\n'; }

            When call coverage::diff::main
            The status should be success
            The stdout should equal 'coverage::diff::run called'
            The stderr should be blank
        End
    End
End
