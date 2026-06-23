Describe 'dev-tools/lib/colors.sh'
    TEST_FLAG=true
    Include lib/colors.sh

    Describe 'colour palette'

        It 'defines and exports the colour palette variables'
            check_palette() {
                printf '%s %s %s %s %s\n' "${BOLD+set}" "${RESET+set}" "${GREEN+set}" "${RED+set}" "${YELLOW+set}"
            }

            When call check_palette
            The status should be success
            The stdout should equal 'set set set set set'
            The stderr should be blank
        End

        It 'loads behind the colour guard'
            The variable COLOR_LOADED should equal 1
        End

        It 'skips re-loading when already loaded'
            reload_colors() { source lib/colors.sh; }

            When call reload_colors
            The status should be success
            The stdout should be blank
            The stderr should be blank
        End

    End
End
