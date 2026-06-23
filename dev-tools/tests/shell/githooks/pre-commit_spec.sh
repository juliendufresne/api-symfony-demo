Describe '.githooks/pre-commit'
    TEST_FLAG=true
    Include .githooks/pre-commit

    create_git_repository_with_all_cases() {
        local project_dir

        if ! command -v git &>/dev/null
        then
            printf 'this test requires git to be installed and accessible in the PATH\n' >&2

            return 1
        fi

        project_dir="${1}"

        # create project with all kind of files
        mkdir -p "${project_dir}/all-committed" \
                 "${project_dir}/all-staged"    \
                 "${project_dir}/all-unstaged"  \
                 "${project_dir}/all-untracked"

        printf 'committed content\n' > "${project_dir}/all-committed/file"
        printf 'staged content\n' > "${project_dir}/all-staged/file"
        printf 'unstaged committed content\n' > "${project_dir}/all-unstaged/file"
        printf 'untracked content\n' > "${project_dir}/all-untracked/file"

        git -C "${project_dir}" init &>/dev/null
        git -C "${project_dir}" config user.email 'test@shellspec.com'
        git -C "${project_dir}" config user.name 'shellspec script runner'
        git -C "${project_dir}" config commit.gpgsign false

        git -C "${project_dir}" add "${project_dir}/all-committed"
        git -C "${project_dir}" add "${project_dir}/all-unstaged"
        git -C "${project_dir}" commit -m 'committed file' &>/dev/null

        printf 'unstaged non-committed change\n' > "${project_dir}/all-unstaged/file"
        git -C "${project_dir}" add "${project_dir}/all-staged"
    }

    # ==========================================================================
    # githooks::pre_commit::non_staged_files::list_untracked
    # ==========================================================================
    Describe 'githooks::pre_commit::non_staged_files::list_untracked'
        wrapper::githooks::pre_commit::non_staged_files::list_untracked() {
            local -i exit_status
            local project_dir
            local real_project_dir

            project_dir="$(mktemp -d -t shellspec-pre-commit.XXXXXXXXXX)"
            real_project_dir="${PROJECT_ROOT:-}"
            PROJECT_ROOT="${project_dir}"

            if ! create_git_repository_with_all_cases "${project_dir}"
            then
                rm -rf "${project_dir}"

                return 1
            fi

            githooks::pre_commit::non_staged_files::list_untracked
            exit_status=$?

            rm -rf "${project_dir}"

            PROJECT_ROOT="${real_project_dir}"

            return "${exit_status}"
        }

        It 'shows untracked files'
            When call wrapper::githooks::pre_commit::non_staged_files::list_untracked
            The status should be success
            The stdout should equal 'all-untracked/file'
            The stderr should be blank
        End

        It 'does not show unstaged files'
            When call wrapper::githooks::pre_commit::non_staged_files::list_untracked
            The status should be success
            The stdout should not include 'all-unstaged/file'
            The stderr should be blank
        End

        It 'does not show staged files'
            When call wrapper::githooks::pre_commit::non_staged_files::list_untracked
            The status should be success
            The stdout should not include 'all-staged/file'
            The stderr should be blank
        End

        It 'does not show committed files'
            When call wrapper::githooks::pre_commit::non_staged_files::list_untracked
            The status should be success
            The stdout should not include 'all-committed/file'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # githooks::pre_commit::non_staged_files::backup
    # ==========================================================================
    Describe 'githooks::pre_commit::non_staged_files::backup'
        expected_patch_content() {
            cat <<- 'EOF'
				diff --git a/all-unstaged/file b/all-unstaged/file
				index 8d882f2..0241f53 100644
				--- a/all-unstaged/file
				+++ b/all-unstaged/file
				@@ -1 +1 @@
				-unstaged committed content
				+unstaged non-committed change
			EOF
        }

        wrapper::githooks::pre_commit::non_staged_files::backup() {
            local -i exit_status
            local project_dir
            local real_project_dir
            local save_dir

            project_dir="$(mktemp -d -t shellspec-pre-commit.XXXXXXXXXX)"
            save_dir="$(mktemp -d -t shellspec-pre-commit.XXXXXXXXXX)"
            mkdir -p "${save_dir}/.git"
            SAVE_DIR="${save_dir}"
            real_project_dir="${PROJECT_ROOT:-}"
            PROJECT_ROOT="${project_dir}"

            if ! create_git_repository_with_all_cases "${project_dir}"
            then
                rm -rf "${project_dir}" "${save_dir}"

                return 1
            fi

            githooks::pre_commit::non_staged_files::backup
            exit_status=$?

            # -- checks: patch file
            if [[ ! -f "${save_dir}/.git/tracked-diff.patch" ]]
            then
                printf 'file .git/tracked-diff.patch was not generated\n' >&2
            elif ! diff -q "${save_dir}/.git/tracked-diff.patch" <(expected_patch_content)
            then
                printf 'file .git/tracked-diff.patch differs from expected\n' >&2
                diff -u "${save_dir}/.git/tracked-diff.patch" <(expected_patch_content) >&2
                echo >&2
                cat "${save_dir}/.git/tracked-diff.patch" >&2
            fi

            # -- checks: project dir content (tracked file only)
            if ! diff -q "${project_dir}/all-unstaged/file" <(printf 'unstaged committed content\n')
            then
                printf 'file all-unstaged/file should have been restored to committed version but is not\n' >&2
                diff -u "${project_dir}/all-unstaged/file" <(printf 'unstaged committed content\n') >&2
            fi

            # -- checks: project dir content (untracked file only)
            if [[ -f "${project_dir}/all-untracked/file" ]]
            then
                printf 'file all-untracked/file should have been removed but is not\n' >&2
            fi

            # -- checks: save dir content (except patch file)
            if [[ ! -f "${save_dir}/all-untracked/file" ]]
            then
                printf 'file all-untracked/file should have been backed up but is not\n' >&2
            fi

            rm -rf "${project_dir}" \
                   "${save_dir}"

            PROJECT_ROOT="${real_project_dir}"

            return "${exit_status}"
        }

        It 'removes unstaged files and creates a patch diff'
            When call wrapper::githooks::pre_commit::non_staged_files::backup
            The status should be success
            # because there's unstaged content
            The stdout should include 'patch file created'
            # because there's unstaged content
            The stdout should include 'unstaged changes moved'
            # because there's untracked content
            The stdout should include 'restore point for untracked files created'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # githooks::pre_commit::non_staged_files::restore
    # ==========================================================================
    Describe 'githooks::pre_commit::non_staged_files::restore'

        It 'does nothing if there is no save point'
            When call githooks::pre_commit::non_staged_files::restore
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'restores unstaged changes along with untracked files'
            create_save_dir_content() {
                local save_dir

                save_dir="${1}"

                mkdir -p "${save_dir}/.git" \
                         "${save_dir}/all-untracked"
                printf 'untracked content\n' > "${save_dir}/all-untracked/file"

                cat > "${save_dir}/.git/tracked-diff.patch" <<- 'EOF'
					diff --git a/all-unstaged/file b/all-unstaged/file
					index 8d882f2..0241f53 100644
					--- a/all-unstaged/file
					+++ b/all-unstaged/file
					@@ -1 +1 @@
					-unstaged committed content
					+unstaged non-committed change
				EOF
            }

            create_project_dir_content() {
                local project_dir

                project_dir="${1}"

                mkdir -p "${project_dir}/all-committed" \
                         "${project_dir}/all-staged"    \
                         "${project_dir}/all-unstaged"

                printf 'committed content\n' > "${project_dir}/all-committed/file"
                printf 'staged content\n' > "${project_dir}/all-staged/file"
                printf 'unstaged committed content\n' > "${project_dir}/all-unstaged/file"
            }

            wrapper::githooks::pre_commit::non_staged_files::restore() {
                local -i exit_status
                local project_dir
                local real_project_dir
                local save_dir

                if ! command -v git &>/dev/null
                then
                    printf 'this test requires git to be installed and accessible in the PATH\n' >&2

                    return 1
                fi

                project_dir="$(mktemp -d -t shellspec-pre-commit.XXXXXXXXXX)"
                save_dir="$(mktemp -d -t shellspec-pre-commit.XXXXXXXXXX)"
                SAVE_DIR="${save_dir}"
                real_project_dir="${PROJECT_ROOT:-}"
                PROJECT_ROOT="${project_dir}"
                create_save_dir_content "${save_dir}"
                create_project_dir_content "${project_dir}"

                githooks::pre_commit::non_staged_files::restore
                exit_status=$?

                # -- checks: patch file applied
                if ! diff -q "${project_dir}/all-unstaged/file" <(printf 'unstaged non-committed change\n')
                then
                    printf 'file all-unstaged/file should have been restored to unstaged version but is not\n' >&2
                    diff -u "${project_dir}/all-unstaged/file" <(printf 'unstaged non-committed change\n') >&2
                fi

                # -- checks: untracked file present in project dir
                if [[ ! -f "${project_dir}/all-untracked/file" ]]
                then
                    printf 'file all-untracked/file should have been restored but is not\n' >&2
                elif ! diff -q "${project_dir}/all-untracked/file" <(printf 'untracked content\n')
                then
                    printf 'file all-untracked/file has been restored but its content does not match expected\n' >&2
                    diff -u "${project_dir}/all-untracked/file" <(printf 'untracked content\n') >&2
                fi

                PROJECT_ROOT="${real_project_dir}"
                rm -rf "${project_dir}" "${save_dir}"

                return "${exit_status}"
            }

            When call wrapper::githooks::pre_commit::non_staged_files::restore
            The status should be success
            The stdout should include 're-applying unstaged changes'
            The stdout should include 're-applying untracked files'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # githooks::pre_commit::cleanup
    # ==========================================================================
    Describe 'githooks::pre_commit::cleanup'

        It 'runs output::cleanup and restore functions no matter what'
            output::cleanup() { printf 'output::cleanup called'; return 3; }
            githooks::pre_commit::non_staged_files::restore() { printf 'githooks::pre_commit::non_staged_files::restore called'; return 4; }

            When call githooks::pre_commit::cleanup
            The status should be success
            The stdout should include 'output::cleanup called'
            The stdout should include 'githooks::pre_commit::non_staged_files::restore called'
            The stderr should be blank
        End

        It 'exit with exit status given in parameter'
            output::cleanup() { :; }
            githooks::pre_commit::non_staged_files::restore() { :; }

            When call githooks::pre_commit::cleanup 99
            The status should equal 99
            The stdout should be blank
            The stderr should be blank
        End

    End

    # ==========================================================================
    # githooks::pre_commit::interrupt
    # ==========================================================================
    Describe 'githooks::pre_commit::interrupt'

        It 'runs cleanup with the provided status and exits with that status'
            wrapper::githooks::pre_commit::interrupt() {
                local -i exit_status

                githooks::pre_commit::cleanup() {
                    printf 'cleanup status: %s\n' "$1"

                    return "$1"
                }

                githooks::pre_commit::interrupt 130
                exit_status=$?

                return ${exit_status}
            }

            When call wrapper::githooks::pre_commit::interrupt
            The status should equal 130
            The stdout should equal 'cleanup status: 130'
            The stderr should be blank
        End

        It 'supports SIGTERM-style exit status'
            wrapper::githooks::pre_commit::interrupt() {
                local -i exit_status

                githooks::pre_commit::cleanup() {
                    printf 'cleanup status: %s\n' "$1"

                    return "$1"
                }

                githooks::pre_commit::interrupt 143
                exit_status=$?

                return ${exit_status}
            }

            When call wrapper::githooks::pre_commit::interrupt
            The status should equal 143
            The stdout should equal 'cleanup status: 143'
            The stderr should be blank
        End

        It 'does not run the EXIT trap again after cleanup'
            wrapper::githooks::pre_commit::interrupt() {
                local -i exit_status

                trap 'printf "exit trap ran\n"' EXIT

                githooks::pre_commit::cleanup() {
                    printf 'cleanup ran\n'

                    return "$1"
                }

                githooks::pre_commit::interrupt 130
                exit_status=$?

                return ${exit_status}
            }

            When call wrapper::githooks::pre_commit::interrupt
            The status should equal 130
            The stdout should equal 'cleanup ran'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # githooks::pre_commit::save_dir::init
    # ==========================================================================
    Describe 'githooks::pre_commit::save_dir::init'

        output::print_pending() { :; }
        output::print_success() { :; }

        It 'creates base_save_dir with .managed sentinel when it does not exist'
            base_dir="$(mktemp -d -t shellspec-pre-commit.XXXXXXXXXX)"
            rm -rf "${base_dir}"
            project_root="${base_dir}/project"

            PROJECT_ROOT="${project_root}"
            TMPDIR="${base_dir}/tmp"
            SAVE_DIR=''
            When call githooks::pre_commit::save_dir::init
            The status should be success
            The stderr should be blank
            The path "${TMPDIR}/pre-commit-hook-files/.managed" should be file

            rm -rf "${base_dir}"
        End

        It 'creates SAVE_DIR with timestamp structure and .git subdirectory'
            base_dir="$(mktemp -d -t shellspec-pre-commit.XXXXXXXXXX)"
            project_root="${base_dir}/project"

            PROJECT_ROOT="${project_root}"
            TMPDIR="${base_dir}/tmp"
            SAVE_DIR=''
            When call githooks::pre_commit::save_dir::init
            The status should be success
            The path "${SAVE_DIR}/.git" should be directory

            rm -rf "${base_dir}"
        End

        It 'fails when base_save_dir exists but .managed sentinel is missing'
            base_dir="$(mktemp -d -t shellspec-pre-commit.XXXXXXXXXX)"
            existing_base="${base_dir}/tmp/pre-commit-hook-files"
            mkdir -p "${existing_base}"

            PROJECT_ROOT="${base_dir}/project"
            TMPDIR="${base_dir}/tmp"
            SAVE_DIR=''
            When call githooks::pre_commit::save_dir::init
            The status should equal 1
            The stdout should include "directory '${existing_base}' exists but is not managed by this hook (missing .managed sentinel)"
            The stderr should be blank

            rm -rf "${base_dir}"
        End

        It 'appends a suffix when a timestamp directory already exists'
            date() { printf '19700101000000'; }

            base_dir="$(mktemp -d -t shellspec-pre-commit.XXXXXXXXXX)"
            project_root="${base_dir}/project"
            slug="${project_root//\//-}"
            base_save="${base_dir}/tmp/pre-commit-hook-files"
            project_save="${base_save}/${slug}"
            mkdir -p "${base_save}"
            touch "${base_save}/.managed"
            mkdir -p "${project_save}/19700101000000"

            PROJECT_ROOT="${project_root}"
            TMPDIR="${base_dir}/tmp"
            SAVE_DIR=''
            When call githooks::pre_commit::save_dir::init
            The status should be success
            The variable SAVE_DIR should include '19700101000000-1'

            rm -rf "${base_dir}"
        End

        It 'fails when 10 backup for the same timestamp already exists'
            output::print_error() { printf "%s" "$*"; }
            date() { printf '19700101000000'; }

            base_dir="$(mktemp -d -t shellspec-pre-commit.XXXXXXXXXX)"
            project_root="${base_dir}/project"
            slug="${project_root//\//-}"
            base_save="${base_dir}/tmp/pre-commit-hook-files"
            project_save="${base_save}/${slug}"
            mkdir -p "${base_save}"
            touch "${base_save}/.managed"
            mkdir -p "${project_save}/19700101000000"
            mkdir -p "${project_save}/19700101000000-1"
            mkdir -p "${project_save}/19700101000000-2"
            mkdir -p "${project_save}/19700101000000-3"
            mkdir -p "${project_save}/19700101000000-4"
            mkdir -p "${project_save}/19700101000000-5"
            mkdir -p "${project_save}/19700101000000-6"
            mkdir -p "${project_save}/19700101000000-7"
            mkdir -p "${project_save}/19700101000000-8"
            mkdir -p "${project_save}/19700101000000-9"

            PROJECT_ROOT="${project_root}"
            TMPDIR="${base_dir}/tmp"
            SAVE_DIR=''
            When call githooks::pre_commit::save_dir::init
            The status should equal 1
            The stdout should include "This means you've attempted more than 10 commits within the second. Are you human?"
            The stderr should be blank

            rm -rf "${base_dir}"
        End

    End

    # ==========================================================================
    # githooks::pre_commit::save_dir::clean_old
    # ==========================================================================
    Describe 'githooks::pre_commit::save_dir::clean_old'

        wrapper::githooks::pre_commit::save_dir::clean_old() {
            local -i exit_status
            local project_save
            local -i nb_save
            local -i index

            nb_save="${1:-0}"

            project_save="$(mktemp -d -t shellspec-pre-commit.XXXXXXXXXX)"
            SAVE_DIR="${project_save}/19700102000000"
            mkdir -p "${SAVE_DIR}"
            for (( index = 0; index < nb_save; index++ ))
            do
                mkdir -p "${project_save}/197001010000$(printf '%02d' "${index}")"
            done

            githooks::pre_commit::save_dir::clean_old
            exit_status=$?

            rm -rf "${project_save}"

            return "${exit_status}"
        }

        It 'does nothing when the script do not plan to create a backup'
            When call githooks::pre_commit::save_dir::clean_old
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'prints a message when there is less than 10 backups'
            When call wrapper::githooks::pre_commit::save_dir::clean_old 8
            The status should be success
            The stdout should include 'no non-staged backups to remove'
            The stderr should be blank
        End

        It 'prints a message when there is less than 10 backups'
            When call wrapper::githooks::pre_commit::save_dir::clean_old 14
            The status should be success
            The stdout should include 'cleaned non-staged session 19700101000000'
            The stdout should include 'cleaned non-staged session 19700101000001'
            The stdout should include 'cleaned non-staged session 19700101000002'
            The stdout should include 'cleaned non-staged session 19700101000003'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # githooks::pre_commit::has_staged_workflow_changes
    # ==========================================================================
    Describe 'githooks::pre_commit::has_staged_workflow_changes'

        git() {
            case "$*" in
                *'diff'*) return 0 ;;
                *) return 2 ;;
            esac
        }

        It 'returns 1 when no files are staged'
            When call githooks::pre_commit::has_staged_workflow_changes
            The status should equal 1
            The stdout should be blank
            The stderr should be blank
        End

        It 'returns 1 when staged files are not workflow-related'
            git() { case "$*" in *'diff'*) printf 'src/Foo.php\nREADME.md\n' ;; *) return 2 ;; esac; }

            When call githooks::pre_commit::has_staged_workflow_changes
            The status should equal 1
            The stdout should be blank
            The stderr should be blank
        End

        It 'detects staged .github/workflows/*.yaml files'
            git() { case "$*" in *'diff'*) printf '.github/workflows/ci.yaml\n' ;; *) return 2 ;; esac; }

            When call githooks::pre_commit::has_staged_workflow_changes
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        It 'detects staged dev-tools/bin/github_workflow_scan.py'
            git() {
                case "$*" in
                    *'diff'*) printf 'dev-tools/bin/github_workflow_scan.py\n' ;;
                    *) return 2 ;;
                esac
            }

            When call githooks::pre_commit::has_staged_workflow_changes
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

    End

    # ==========================================================================
    # githooks::pre_commit::print_fix_summary
    # ==========================================================================
    Describe 'githooks::pre_commit::print_fix_summary'

        It 'prints a helpful message when the linter is unknown'
            When call githooks::pre_commit::print_fix_summary unknown
            The status should be success
            The stdout should include 'The following checks failed'
            The stdout should include 'unknown linter "unknown"'
            The stdout should include 'add a fix helper for it in githooks::pre_commit::print_fix_summary'
            The stdout should include 'To fix the remaining violations'
            The stderr should be blank
        End

        Describe 'provides helpful message when one linter fail'
            Parameters
                'deptrac' 'make deptrac' 'make deptrac' 'to see dependency violations'
                'php' 'make lint-php' 'make fix-php' 'to fix the violations'
                'prettier' 'make lint-prettier' 'make fix-prettier' 'to fix the violations'
                'shell' 'make lint-shell' 'make lint-shell' 'to see the remaining issues'
            End

            It "for ${1}"
                When call githooks::pre_commit::print_fix_summary "${1}"
                The status should be success
                The line 2 of stdout should include 'The following checks failed'
                The line 3 of stdout should include "$2"
                The line 5 of stdout should include 'To fix the remaining violations:'
                The line 7 of stdout should include 'git diff > ~/wip.patch && git checkout -- .'
                The line 7 of stdout should include 'save and clear tracked unstaged changes'
                The line 8 of stdout should include "$3"
                The line 8 of stdout should include "$4"
                The line 9 of stdout should include 'git add -u'
                The line 9 of stdout should include 're-stage the fixed files'
                The line 10 of stdout should include 'git apply ~/wip.patch && rm ~/wip.patch'
                The line 10 of stdout should include 'restore tracked unstaged changes'
                The line 11 of stdout should include 'git commit'
                The stderr should be blank
            End
        End

        It "provides helpful message when github workflow linter fails"
            When call githooks::pre_commit::print_fix_summary "workflows"
            The status should be success
            The line 2 of stdout should include 'The following checks failed'
            The line 3 of stdout should include 'github workflows'
            The line 5 of stdout should include 'To fix the remaining violations:'
            The line 7 of stdout should include 'git diff > ~/wip.patch && git checkout -- .'
            The line 7 of stdout should include 'save and clear tracked unstaged changes'
            The line 8 of stdout should include 'make lint-github-workflows'
            The line 8 of stdout should include 'to see the remaining issues'
            The line 9 of stdout should include 'make fix-github-workflows'
            The line 9 of stdout should include 'to fix format violations'
            The line 10 of stdout should include 'git add -u'
            The line 10 of stdout should include 're-stage the fixed files'
            The line 11 of stdout should include 'git apply ~/wip.patch && rm ~/wip.patch'
            The line 11 of stdout should include 'restore tracked unstaged changes'
            The line 12 of stdout should include 'git commit'
            The stderr should be blank
        End

    End

    # ==========================================================================
    # githooks::pre_commit::main
    # ==========================================================================
    Describe 'githooks::pre_commit::main'
        githooks::pre_commit::non_staged_files::list_untracked() { :; }
        git() { :; }  # git diff (no unstaged changes), git ls-files (no untracked files)
        make() { :; } # no checkers by default

        # allows testing blank output
        output::print_stage() { :; }
        output::print_pending() { :; }

        githooks::pre_commit::has_staged_workflow_changes() { return 1; }  # no workflow changes by default
        githooks::pre_commit::non_staged_files::restore() { :; }
        githooks::pre_commit::print_fix_summary() { :; }

        It 'returns 0 when all linters pass'
            output::print_success() { :; }

            When call githooks::pre_commit::main
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

        # -- check linters
        Describe 'reports error when one a linter fails'
            githooks::pre_commit::has_staged_workflow_changes() { :; }
            Parameters
                lint-php 0 'PHP files: no format error'
                lint-php 1 'PHP style violations found'
                deptrac 0 'PHP layers: no dependencies leak'
                deptrac 1 'dependencies violations found'
                lint-prettier 0 'regular files: no format error'
                lint-prettier 1 'Prettier formatting violations found'
                lint-shell 0 'shell scripts: no format error'
                lint-shell 1 'shell scripts violations found'
                lint-github-workflows 0 'github workflows'
                lint-github-workflows 1 'workflow format or structural errors'
            End

            Example "with ${1}"
                wrapper::githooks::pre_commit::main() {
                    local make_command
                    local make_result

                    make_command="${1}"
                    make_result="${2}"

                    make() {
                        case "$*" in
                            *"${make_command}"*)
                                return "${make_result}"
                                ;;
                            *)
                                return 0
                                ;;
                        esac
                    }

                    githooks::pre_commit::main

                    return $?
                }

                When call wrapper::githooks::pre_commit::main "${1}" "${2}"
                The status should equal ${2}
                The stdout should include "${3}"
                The stderr should be blank
            End

        End

        # -- special case: no workflow changes
        It 'reports when there is no github workflow cahnges'
            When call githooks::pre_commit::main
            The status should be success
            The stdout should include 'no github workflow changes'
            The stderr should be blank
        End

        # -- check backup/restore of unstaged/untracked files
        Describe 'backups and restores files'
            githooks::pre_commit::non_staged_files::list_untracked() { printf 'one-file\n'; }
            githooks::pre_commit::save_dir::init() { SAVE_DIR='with-a-path'; }
            githooks::pre_commit::save_dir::clean_old() { printf 'githooks::pre_commit::save_dir::clean_old called\n'; }
            githooks::pre_commit::non_staged_files::backup() { printf 'githooks::pre_commit::non_staged_files::backup called\n'; }
            githooks::pre_commit::non_staged_files::restore() { printf 'githooks::pre_commit::non_staged_files::restore called\n'; }
            githooks::pre_commit::cleanup() { :; }

            It 'when the there is no linter errors'
                When call githooks::pre_commit::main
                The status should be success
                The stdout should include 'githooks::pre_commit::save_dir::clean_old called'
                The stdout should include 'githooks::pre_commit::non_staged_files::backup called'
                The stdout should include 'githooks::pre_commit::non_staged_files::restore called'
                The stdout should include 'Backup available at:'
                The stdout should include 'with-a-path'
                The stderr should be blank
            End

            It 'even when a linter fails'
                make() { return 1; }

                When call githooks::pre_commit::main
                The status should equal 1
                The stdout should include 'githooks::pre_commit::save_dir::clean_old called'
                The stdout should include 'githooks::pre_commit::non_staged_files::backup called'
                The stdout should include 'githooks::pre_commit::non_staged_files::restore called'
                The stdout should include 'Backup available at:'
                The stdout should include 'with-a-path'
                The stderr should be blank
            End

            It 'or fails immediately when it can not create a save point'
                githooks::pre_commit::save_dir::init() { return 99; }

                When call githooks::pre_commit::main
                The status should equal 1
                The stdout should not include 'githooks::pre_commit::save_dir::clean_old called'
                The stdout should not include 'githooks::pre_commit::non_staged_files::backup called'
                The stdout should not include 'githooks::pre_commit::non_staged_files::restore called'
                The stderr should be blank
            End
        End

    End

End
