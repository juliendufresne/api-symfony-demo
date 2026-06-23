Describe '.githooks/commit-msg'
    TEST_FLAG=true
    Include .githooks/commit-msg

    # ==========================================================================
    # githooks::commit_msg::run_commitlint
    # ==========================================================================
    Describe 'githooks::commit_msg::run_commitlint'

        docker::dev_tools::run_commitlint() { :; }

        It 'succeeds when commitlint passes'
            When call githooks::commit_msg::run_commitlint '/dev/null'
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'fails when commitlint reports violations'
            docker::dev_tools::run_commitlint() { printf 'subject may not be empty\n'; return 1; }

            When call githooks::commit_msg::run_commitlint '/dev/null'
            The status should equal 1
            The stdout should include 'subject may not be empty'
            The stderr should be blank
        End

        It 'strips comment lines before passing the message to commitlint'
            docker::dev_tools::run_commitlint() { cat > /dev/null; }

            tmp_file="$(mktemp)"
            printf '# this is a git comment\nfeat: real message\n' > "${tmp_file}"

            When call githooks::commit_msg::run_commitlint "${tmp_file}"
            The status should be success
            The stdout should be blank
            The stderr should be blank

            rm -f "${tmp_file}"
        End

    End

    # ==========================================================================
    # githooks::commit_msg::main
    # ==========================================================================
    Describe 'githooks::commit_msg::main'

        docker::is_installed() { :; }
        docker::is_running() { :; }
        githooks::commit_msg::run_commitlint() { :; }

        It 'succeeds when docker is running and commit message is valid'
            When call githooks::commit_msg::main ''
            The status should be success
            The stdout should include 'valid commit message format'
            The stderr should be blank
        End

        It 'fails and reports hook context when docker is not installed'
            docker::is_installed() { return 2; }

            When call githooks::commit_msg::main ''
            The status should equal 1
            The stdout should include 'checking commit message format'
            The stdout should include 'docker is not installed'
            The stderr should be blank
        End

        It 'fails and reports hook context when docker is not running'
            docker::is_running() { return 2; }

            When call githooks::commit_msg::main ''
            The status should equal 1
            The stdout should include 'checking commit message format'
            The stdout should include 'docker is not running'
            The stderr should be blank
        End

        It 'fails and reports format guide when commitlint finds violations'
            githooks::commit_msg::run_commitlint() { printf 'subject may not be empty\n'; return 1; }

            When call githooks::commit_msg::main ''
            The status should equal 1
            The stdout should include 'Conventional Commits'
            The stderr should be blank
        End

        It 'includes violation details in the error output'
            githooks::commit_msg::run_commitlint() { printf 'subject may not be empty\n'; return 1; }

            When call githooks::commit_msg::main ''
            The status should equal 1
            The stdout should include 'subject may not be empty'
            The stderr should be blank
        End

        It 'strips npm noise from commitlint output'
            githooks::commit_msg::run_commitlint() {
                printf 'npm warn something\nsubject may not be empty\n'
                return 1
            }

            When call githooks::commit_msg::main ''
            The status should equal 1
            The stdout should include 'subject may not be empty'
            The stdout should not include 'npm warn'
            The stderr should be blank
        End

    End

End
