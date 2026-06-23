Describe 'dev-tools/lib/coverage-diff.sh'
    TEST_FLAG=true
    Include lib/coverage-diff.sh

    # ==========================================================================
    # coverage::diff::read_git_target_branch
    # ==========================================================================
    Describe 'coverage::diff::read_git_target_branch'

        wrapper::coverage::diff::read_git_target_branch() {
            local -i exit_status
            local real_project_root
            local tmp_dir

            tmp_dir="$(mktemp -d -t shellspec-coverage-diff.XXXXXXXXXX)"
            real_project_root="${PROJECT_ROOT:-}"
            PROJECT_ROOT="${tmp_dir}"

            "$@"

            coverage::diff::read_git_target_branch "$@"
            exit_status=$?

            rm -r "${tmp_dir}"
            PROJECT_ROOT="${real_project_root}"

            return "${exit_status}"
        }

        It 'returns main when neither .env nor .env.local exists'
            When call wrapper::coverage::diff::read_git_target_branch
            The status should be success
            The stdout should equal 'main'
            The stderr should be blank
        End

        It 'reads GIT_TARGET_BRANCH from .env'
            write_env() { printf 'GIT_TARGET_BRANCH=develop\n' > "${PROJECT_ROOT}/.env"; }

            When call wrapper::coverage::diff::read_git_target_branch write_env
            The status should be success
            The stdout should equal 'develop'
            The stderr should be blank
        End

        It 'returns main when .env does not contain GIT_TARGET_BRANCH'
            write_env() { touch "${PROJECT_ROOT}/.env"; }

            When call wrapper::coverage::diff::read_git_target_branch write_env
            The status should be success
            The stdout should equal 'main'
            The stderr should be blank
        End

        It 'overrides .env value with .env.local'
            write_env() {
                printf 'GIT_TARGET_BRANCH=develop\n' > "${PROJECT_ROOT}/.env"
                printf 'GIT_TARGET_BRANCH=staging\n' > "${PROJECT_ROOT}/.env.local"
            }

            When call wrapper::coverage::diff::read_git_target_branch write_env
            The status should be success
            The stdout should equal 'staging'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # coverage::diff::resolve_compare_branch
    # ==========================================================================
    Describe 'coverage::diff::resolve_compare_branch'

        It 'returns origin/main when that ref exists'
            git() {
                case "$*" in
                    *'rev-parse'*'origin/main'*) return 0 ;;
                    *) return 1 ;;
                esac
            }

            When call coverage::diff::resolve_compare_branch 'main'
            The status should be success
            The stdout should equal 'origin/main'
            The stderr should be blank
        End

        It 'returns main when only the local branch exists'
            git() {
                case "$*" in
                    *'origin/main'*) return 1 ;;
                    *'rev-parse'*) return 0 ;;
                    *) return 1 ;;
                esac
            }

            When call coverage::diff::resolve_compare_branch 'main'
            The status should be success
            The stdout should equal 'main'
            The stderr should be blank
        End

        It 'returns HEAD~1 and prints warning when neither origin/main nor main exists'
            git() { return 1; }

            When call coverage::diff::resolve_compare_branch 'main'
            The status should be success
            The stdout should equal 'HEAD~1'
            The stderr should equal 'coverage-diff: warning: neither origin/main nor main exists; comparing against HEAD~1'
        End

        It 'passes through origin/main unchanged when name already has a slash and ref exists'
            git() {
                case "$*" in
                    *'rev-parse'*'origin/main'*) return 0 ;;
                    *) return 1 ;;
                esac
            }

            When call coverage::diff::resolve_compare_branch 'origin/main'
            The status should be success
            The stdout should equal 'origin/main'
            The stderr should be blank
        End

        It 'falls back to HEAD~1 when slashed name does not exist'
            git() { return 1; }

            When call coverage::diff::resolve_compare_branch 'origin/main'
            The status should be success
            The stdout should equal 'HEAD~1'
            The stderr should equal 'coverage-diff: warning: origin/main does not exist; comparing against HEAD~1'
        End

    End

    # ==========================================================================
    # coverage::diff::has_diff_cover
    # ==========================================================================
    Describe 'coverage::diff::has_diff_cover'

        It 'returns 0 when diff-cover is in path'
            wrapper::coverage::diff::has_diff_cover() {
                local -i exit_status
                local tmp_dir

                tmp_dir="$(mktemp -d -t shellspec-coverage-diff.XXXXXXXXXX)"
                touch "${tmp_dir}/diff-cover"
                PATH="${tmp_dir}:${PATH}"

                coverage::diff::has_diff_cover
                exit_status=$?

                rm -r "${tmp_dir}"

                return "${exit_status}"
            }

            When call wrapper::coverage::diff::has_diff_cover
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'returns 1 when diff-cover is not in path'
            PATH="/no-such-path-$$"
            When call coverage::diff::has_diff_cover
            The status should equal 1
            The stdout should be blank
            The stderr should be blank
        End

    End

    # ==========================================================================
    # coverage::diff::normalize_report
    # ==========================================================================
    Describe 'coverage::diff::normalize_report'

        wrapper::coverage::diff::normalize_report() {
            local -i exit_status
            local real_project_root
            local tmp_dir

            real_project_root="${PROJECT_ROOT:-}"
            tmp_dir="$(mktemp -d -t shellspec-coverage-diff.XXXXXXXXXX)"
            PROJECT_ROOT="${tmp_dir}"
            mkdir -p "${tmp_dir}/var/coverage/php"

            "$@"

            coverage::diff::normalize_report
            exit_status=$?

            cat "${PROJECT_ROOT}/${COVERAGE_DIFF_NORMALIZED_REPORT}"

            rm -rf "${tmp_dir}"
            PROJECT_ROOT="${real_project_root}"

            return "${exit_status}"
        }

        It 'replaces an absolute source path with its basename'
            write_report() {
                printf '<source>/app/src</source>' \
                    > "${PROJECT_ROOT}/${COVERAGE_DIFF_REPORT}"
            }

            When call wrapper::coverage::diff::normalize_report write_report
            The status should be success
            The stdout should equal '<source>src</source>'
            The stderr should be blank
        End

        It 'passes through content unchanged when no absolute source path is present'
            write_report() {
                printf '<source>src</source>' \
                    > "${PROJECT_ROOT}/${COVERAGE_DIFF_REPORT}"
            }

            When call wrapper::coverage::diff::normalize_report write_report
            The status should be success
            The stdout should equal '<source>src</source>'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # coverage::diff::run
    # ==========================================================================
    Describe 'coverage::diff::run'

        It 'runs diff-cover directly when already in the dev container'
            coverage::diff::read_git_target_branch() { printf '%s' 'main'; }
            coverage::diff::resolve_compare_branch() { printf '%s' 'origin/main'; }
            coverage::diff::normalize_report() { :; }
            coverage::diff::has_diff_cover() { return 0; }
            diff-cover() { printf 'diff-cover %s\n' "$*"; }

            When call coverage::diff::run
            The status should be success
            The stdout should equal 'diff-cover var/coverage/php/cobertura.diff.xml --compare-branch=origin/main --include-untracked --total-percent-float --fail-under=100'
            The stderr should be blank
        End

        It 'runs diff-cover via docker when not in the dev container'
            coverage::diff::read_git_target_branch() { printf '%s' 'main'; }
            coverage::diff::resolve_compare_branch() { printf '%s' 'origin/main'; }
            coverage::diff::normalize_report() { :; }
            coverage::diff::has_diff_cover() { return 1; }

            docker::dev_tools::fill_run_args() {
                local -n _ref="$1"
                _ref=(run --rm dev-tools)
            }
            docker() { printf 'docker %s\n' "$*"; }

            When call coverage::diff::run
            The status should be success
            The stdout should equal 'docker run --rm dev-tools diff-cover var/coverage/php/cobertura.diff.xml --compare-branch=origin/main --include-untracked --total-percent-float --fail-under=100'
            The stderr should be blank
        End

    End

End
