Describe 'dev-tools/lib/output.sh'
    TEST_FLAG=true
    Include lib/output.sh

    # ==========================================================================
    # output::print_stage
    # ==========================================================================
    Describe 'output::print_stage'

        It 'shows the message in parameters'
            When call output::print_stage 'emote' 'it should show'
            The status should be success
            The stdout should include 'emote'
            The stdout should include 'it should show'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # output::print_success
    # ==========================================================================
    Describe 'output::print_success'

        It 'shows the message in parameters'
            When call output::print_success 'it should show'
            The status should be success
            The stdout should include 'it should show'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # output::print_error
    # ==========================================================================
    Describe 'output::print_error'

        It 'shows the message and hint in parameters'
            When call output::print_error 'it should show' 'this is an hint'
            The status should be success
            The stdout should include 'it should show'
            The stdout should include 'this is an hint'
            The stderr should be blank
        End

        It 'includes an output if provided'
            When call output::print_error 'it should show' 'this is an hint' 'extra output'
            The status should be success
            The stdout should include 'it should show'
            The stdout should include 'this is an hint'
            The stdout should include 'extra output'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # output::cleanup
    # ==========================================================================
    Describe 'output::cleanup'

        output::clear_pending() { :; }

        It 'returns 0 when previous commands returns 0'
            wrapper::output::cleanup() {
                [[ 0 -eq 0 ]]
                output::cleanup

                return $?
            }

            When call wrapper::output::cleanup
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'returns an error when previous commands returns an error'
            wrapper::output::cleanup() {
                [[ 0 -ne 0 ]]
                output::cleanup

                return $?
            }

            When call wrapper::output::cleanup
            The status should equal 1
            The stdout should be blank
            The stderr should be blank
        End

    End

    # ==========================================================================
    # output::clear_pending
    # ==========================================================================
    Describe 'output::clear_pending'

        It 'is a no-op when no pending message is set'
            When call output::clear_pending
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'produces no output on non-TTY when a pending message is set'
            _OUTPUT_PENDING_MESSAGE='Building Docker image'
            When call output::clear_pending
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        Describe 'followed by print_success'

            pending_then_success() {
                output::print_pending 'Building Docker image'
                output::print_success 'Image ready'
            }

            It 'shows the pending indicator then the success message'
                When call pending_then_success
                The status should be success
                The stdout should include '…'
                The stdout should include 'Building Docker image'
                The stdout should include '✓'
                The stdout should include 'Image ready'
                The stderr should be blank
            End

        End

        Describe 'followed by print_error'

            pending_then_error() {
                output::print_pending 'Starting Traefik'
                output::print_error 'Starting Traefik' 'check docker is running'
            }

            It 'shows the pending indicator then the error message'
                When call pending_then_error
                The status should be success
                The stdout should include '…'
                The stdout should include 'Starting Traefik'
                The stdout should include '✗'
                The stdout should include 'check docker is running'
                The stderr should be blank
            End

        End

    End

    # ==========================================================================
    # output::print_pending
    # ==========================================================================
    Describe 'output::print_pending'

        It 'prints an ellipsis and the message to stdout on non-TTY'
            When call output::print_pending 'Building Docker image'
            The status should be success
            The stdout should include '…'
            The stdout should include 'Building Docker image'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # output::clear_pending::tty
    # ==========================================================================
    Describe 'output::clear_pending::tty'

        It 'outputs spaces to erase the pending line'
            When call output::clear_pending::tty 'Building Docker image'
            The status should be success
            The stdout should not be blank
            The stderr should be blank
        End

        It 'kills the spinner and resets the PID when one is active'
            wrapper::output::clear_pending::tty() {
                local -i exit_status

                sleep 100 &
                _OUTPUT_SPINNER_PID=$!

                output::clear_pending::tty 'Building Docker image'
                exit_status=$?

                printf 'spinner_pid=%d\n' "${_OUTPUT_SPINNER_PID}"

                return "${exit_status}"
            }

            When call wrapper::output::clear_pending::tty
            The status should be success
            The stdout should include 'spinner_pid=0'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # output::print_pending::tty::loop
    # ==========================================================================
    Describe 'output::print_pending::tty::loop'

        wrapper::output::print_pending::tty::loop() {
            local -i exit_status
            local -i pid

            output::print_pending::tty::loop "$1" &
            pid=$!
            sleep 0.1
            kill "${pid}" 2>/dev/null
            wait "${pid}" 2>/dev/null || true
            exit_status=$?

            printf 'loop started\n'

            return "${exit_status}"
        }

        It 'runs successfully as a background process'
            When call wrapper::output::print_pending::tty::loop 'Building Docker image'
            The status should be success
            The stdout should equal 'loop started'
            The stderr should be blank
        End

        It 'produces no output on non-TTY'
            wrapper::output::print_pending::tty::loop() {
                local -i exit_status
                local -i pid

                output::print_pending::tty::loop "$1" &
                pid=$!
                sleep 0.1
                kill "${pid}" 2>/dev/null
                wait "${pid}" 2>/dev/null || true
                exit_status=$?

                return "${exit_status}"
            }

            When call wrapper::output::print_pending::tty::loop 'Building Docker image'
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

    End

    # ==========================================================================
    # output::print_pending::tty
    # ==========================================================================
    Describe 'output::print_pending::tty'

        wrapper::output::print_pending::tty() {
            local -i exit_status
            local message

            message="$1"

            output::print_pending::tty "${message}"
            exit_status=$?

            if [[ "${_OUTPUT_SPINNER_PID}" -gt 0 ]]
            then
                kill "${_OUTPUT_SPINNER_PID}" 2>/dev/null
                wait "${_OUTPUT_SPINNER_PID}" 2>/dev/null || true
                printf 'spinner started\n'
            fi

            return "${exit_status}"
        }

        It 'prints the first spinner frame and message'
            When call wrapper::output::print_pending::tty 'Building Docker image'
            The status should be success
            The stdout should include '⠋'
            The stdout should include 'Building Docker image'
            The stderr should be blank
        End

        It 'starts a spinner background process'
            When call wrapper::output::print_pending::tty 'Building Docker image'
            The status should be success
            The stdout should include 'spinner started'
            The stderr should be blank
        End

    End

End
