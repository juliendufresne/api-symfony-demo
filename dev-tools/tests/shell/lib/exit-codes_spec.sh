Describe 'dev-tools/lib/exit-codes.sh'
    TEST_FLAG=true
    Include lib/exit-codes.sh

    Describe 'install exit codes'

        It 'defines the docker-down install exit code'
            The variable E_INSTALL_DOCKER_DOWN should equal 3
        End

        It 'loads behind the exit-codes guard'
            The variable EXIT_CODES_LOADED should equal 1
        End

        It 'skips re-loading when already loaded'
            reload_codes() { source lib/exit-codes.sh; }

            When call reload_codes
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

    End
End
