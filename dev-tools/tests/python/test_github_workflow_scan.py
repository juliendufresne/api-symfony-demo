import pathlib
import sys
import pytest
import github_workflow_scan as gws

# ==============================================================================
# parse_args
# ==============================================================================

class TestParseArgs:
    def test_no_args_returns_defaults(self):
        opts = gws.parse_args([])
        assert opts.fix_format is False
        assert opts.update is False
        assert opts.report_outdated is False
        assert opts.workflows_dir == ''

    def test_fix_format_flag(self):
        opts = gws.parse_args(['--fix-format'])
        assert opts.fix_format is True
        assert opts.update is False
        assert opts.report_outdated is False
        assert opts.workflows_dir == ''

    def test_update_flag(self):
        opts = gws.parse_args(['--update'])
        assert opts.fix_format is False
        assert opts.update is True
        assert opts.workflows_dir == ''

    def test_report_outdated_flag(self):
        opts = gws.parse_args(['--report-outdated'])
        assert opts.report_outdated is True
        assert opts.fix_format is False
        assert opts.update is False

    def test_fix_format_and_update_flags(self):
        opts = gws.parse_args(['--fix-format', '--update'])
        assert opts.fix_format is True
        assert opts.update is True

    def test_flags_order_does_not_matter(self):
        opts = gws.parse_args(['--update', '--fix-format'])
        assert opts.fix_format is True
        assert opts.update is True

    def test_all_flags_combined(self):
        opts = gws.parse_args(['--fix-format', '--report-outdated', '--update'])
        assert opts.fix_format is True
        assert opts.report_outdated is True
        assert opts.update is True

    def test_positional_sets_workflows_dir(self):
        opts = gws.parse_args(['.github/workflows'])
        assert opts.workflows_dir == '.github/workflows'
        assert opts.fix_format is False
        assert opts.update is False

    def test_flags_and_positional(self):
        opts = gws.parse_args(['--fix-format', '--update', 'path/to/workflows'])
        assert opts.fix_format is True
        assert opts.update is True
        assert opts.workflows_dir == 'path/to/workflows'

    def test_short_help_flag_raises(self):
        with pytest.raises(gws.HelpRequested):
            gws.parse_args(['-h'])

    def test_long_help_flag_raises(self):
        with pytest.raises(gws.HelpRequested):
            gws.parse_args(['--help'])

    def test_unknown_option_raises(self):
        with pytest.raises(gws.UsageError, match='unknown option: --foo'):
            gws.parse_args(['--foo'])

    def test_unknown_short_option_raises(self):
        with pytest.raises(gws.UsageError, match='unknown option: -x'):
            gws.parse_args(['-x'])

    def test_two_positional_args_raises(self):
        with pytest.raises(gws.UsageError, match='unexpected argument: second'):
            gws.parse_args(['first', 'second'])


# ==============================================================================
# resolve_workflows_dir
# ==============================================================================

class TestResolveWorkflowsDir:
    def test_explicit_existing_dir_returns_path(self, tmp_path):
        result = gws.resolve_workflows_dir(str(tmp_path))
        assert result == tmp_path

    def test_explicit_missing_dir_raises(self):
        with pytest.raises(gws.UsageError, match='directory not found'):
            gws.resolve_workflows_dir('/nonexistent/path/zzzzzz')

    def test_empty_falls_back_to_github_workflows(self, tmp_path, monkeypatch):
        workflows = tmp_path / '.github' / 'workflows'
        workflows.mkdir(parents=True)
        monkeypatch.setattr(gws, 'ROOT_DIR', tmp_path)
        assert gws.resolve_workflows_dir('') == workflows

    def test_empty_no_fallback_raises(self, tmp_path, monkeypatch):
        monkeypatch.setattr(gws, 'ROOT_DIR', tmp_path)
        with pytest.raises(gws.UsageError, match='no workflow directory found'):
            gws.resolve_workflows_dir('')


# ==============================================================================
# version_gt / _semver_key
# ==============================================================================

class TestVersionGt:
    def test_higher_patch_is_greater(self):
        assert gws.version_gt('v1.2.3', 'v1.2.2') is True

    def test_same_version_is_not_greater(self):
        assert gws.version_gt('v1.2.3', 'v1.2.3') is False

    def test_lower_patch_is_not_greater(self):
        assert gws.version_gt('v1.2.2', 'v1.2.3') is False

    def test_higher_minor_beats_higher_patch(self):
        assert gws.version_gt('v1.3.0', 'v1.2.9') is True

    def test_higher_major_beats_all(self):
        assert gws.version_gt('v2.0.0', 'v1.9.9') is True

    def test_lower_minor_is_not_greater(self):
        assert gws.version_gt('v1.2.0', 'v1.3.0') is False

    def test_lower_major_is_not_greater(self):
        assert gws.version_gt('v1.9.9', 'v2.0.0') is False


# ==============================================================================
# tag_to_sha / sha_to_tag / latest_semver_tag
# ==============================================================================

SHA  = 'a' * 40
SHA2 = 'b' * 40


class TestTagToSha:
    def test_annotated_tag_returns_dereferenced_sha(self):
        def fake_ls_remote(*args):
            return f'{SHA}\trefs/tags/v1.0.0\n{SHA2}\trefs/tags/v1.0.0^{{}}\n'
        assert gws.tag_to_sha('owner/repo', 'v1.0.0', fake_ls_remote) == SHA2

    def test_uses_default_ls_remote_when_not_provided(self, monkeypatch):
        calls = []

        def fake_default_ls_remote(*args):
            calls.append(args)
            return f'{SHA}\trefs/tags/v1.0.0\n'

        monkeypatch.setattr(gws, '_ls_remote', fake_default_ls_remote)

        assert gws.tag_to_sha('owner/repo', 'v1.0.0') == SHA
        assert calls == [(
            'https://github.com/owner/repo.git',
            'refs/tags/v1.0.0',
            'refs/tags/v1.0.0^{}',
        )]

    def test_lightweight_tag_returns_direct_sha(self):
        def fake_ls_remote(*args):
            return f'{SHA}\trefs/tags/v1.0.0\n'
        assert gws.tag_to_sha('owner/repo', 'v1.0.0', fake_ls_remote) == SHA

    def test_empty_output_returns_empty_string(self):
        assert gws.tag_to_sha('owner/repo', 'v1.0.0', lambda *a: '') == ''

    def test_malformed_lines_skipped(self):
        def fake_ls_remote(*args):
            return 'no-tab-here\n'
        assert gws.tag_to_sha('owner/repo', 'v1.0.0', fake_ls_remote) == ''

    def test_deref_entry_wins_over_direct_entry(self):
        # When both direct and ^{} entries exist, ^{} (annotated commit SHA) wins.
        def fake_ls_remote(*args):
            return f'{SHA}\trefs/tags/v1.0.0\n{SHA2}\trefs/tags/v1.0.0^{{}}\n'
        result = gws.tag_to_sha('owner/repo', 'v1.0.0', fake_ls_remote)
        assert result == SHA2
        assert result != SHA


class TestShaToTag:
    def test_returns_semver_tag_matching_sha(self):
        def fake_ls_remote(*args):
            return f'{SHA}\trefs/tags/v1.2.3\n'
        assert gws.sha_to_tag('owner/repo', SHA, fake_ls_remote) == 'v1.2.3'

    def test_uses_default_ls_remote_when_not_provided(self, monkeypatch):
        calls = []

        def fake_default_ls_remote(*args):
            calls.append(args)
            return f'{SHA}\trefs/tags/v1.2.3\n'

        monkeypatch.setattr(gws, '_ls_remote', fake_default_ls_remote)

        assert gws.sha_to_tag('owner/repo', SHA) == 'v1.2.3'
        assert calls == [(
            '--tags',
            'https://github.com/owner/repo.git',
        )]

    def test_returns_highest_semver_when_multiple_tags_on_sha(self):
        def fake_ls_remote(*args):
            return (
                f'{SHA}\trefs/tags/v1.0.0\n'
                f'{SHA}\trefs/tags/v1.2.0\n'
                f'{SHA}\trefs/tags/v1.1.0\n'
            )
        assert gws.sha_to_tag('owner/repo', SHA, fake_ls_remote) == 'v1.2.0'

    def test_ignores_non_semver_tags(self):
        def fake_ls_remote(*args):
            return f'{SHA}\trefs/tags/latest\n{SHA}\trefs/tags/v1.0.0\n'
        assert gws.sha_to_tag('owner/repo', SHA, fake_ls_remote) == 'v1.0.0'

    def test_ignores_different_sha(self):
        def fake_ls_remote(*args):
            return f'{SHA2}\trefs/tags/v1.0.0\n'
        assert gws.sha_to_tag('owner/repo', SHA, fake_ls_remote) == ''

    def test_empty_output_returns_empty_string(self):
        assert gws.sha_to_tag('owner/repo', SHA, lambda *a: '') == ''

    def test_strips_deref_suffix_from_tag_name(self):
        def fake_ls_remote(*args):
            return f'{SHA}\trefs/tags/v1.0.0^{{}}\n'
        assert gws.sha_to_tag('owner/repo', SHA, fake_ls_remote) == 'v1.0.0'


class TestLatestSemverTag:
    def test_returns_highest_semver(self):
        def fake_ls_remote(*args):
            return (
                'sha1\trefs/tags/v1.0.0\n'
                'sha2\trefs/tags/v2.0.0\n'
                'sha3\trefs/tags/v1.5.0\n'
            )
        assert gws.latest_semver_tag('owner/repo', fake_ls_remote) == 'v2.0.0'

    def test_uses_default_ls_remote_when_not_provided(self, monkeypatch):
        calls = []

        def fake_default_ls_remote(*args):
            calls.append(args)
            return (
                'sha1\trefs/tags/v1.0.0\n'
                'sha2\trefs/tags/v1.2.0\n'
            )

        monkeypatch.setattr(gws, '_ls_remote', fake_default_ls_remote)

        assert gws.latest_semver_tag('owner/repo') == 'v1.2.0'
        assert calls == [(
            '--tags',
            '--refs',
            'https://github.com/owner/repo.git',
        )]

    def test_ignores_non_semver_tags(self):
        def fake_ls_remote(*args):
            return 'sha1\trefs/tags/v1.0.0\nsha2\trefs/tags/latest\n'
        assert gws.latest_semver_tag('owner/repo', fake_ls_remote) == 'v1.0.0'

    def test_empty_output_returns_empty_string(self):
        assert gws.latest_semver_tag('owner/repo', lambda *a: '') == ''

    def test_single_version(self):
        def fake_ls_remote(*args):
            return 'sha1\trefs/tags/v3.2.1\n'
        assert gws.latest_semver_tag('owner/repo', fake_ls_remote) == 'v3.2.1'

    def test_only_non_semver_tags_returns_empty_string(self):
        def fake_ls_remote(*args):
            return 'sha1\trefs/tags/latest\nsha2\trefs/tags/stable\n'
        assert gws.latest_semver_tag('owner/repo', fake_ls_remote) == ''

# ==============================================================================
# _ls_remote
# ==============================================================================

class TestLsRemote:
    def test_runs_git_ls_remote_with_passed_args(self, monkeypatch):
        calls = []

        def fake_check_output(cmd, stderr=None, text=None):
            calls.append((cmd, stderr, text))
            return 'abc\trefs/tags/v1.0.0\n'

        monkeypatch.setattr(gws.subprocess, 'check_output', fake_check_output)

        assert gws._ls_remote('--tags', 'https://github.com/owner/repo.git') == 'abc\trefs/tags/v1.0.0\n'
        assert calls == [(
            ['git', 'ls-remote', '--tags', 'https://github.com/owner/repo.git'],
            gws.subprocess.DEVNULL,
            True,
        )]

    def test_returns_empty_string_when_git_fails(self, monkeypatch):
        def fake_check_output(*args, **kwargs):
            raise gws.subprocess.CalledProcessError(128, args[0])

        monkeypatch.setattr(gws.subprocess, 'check_output', fake_check_output)

        assert gws._ls_remote('https://github.com/owner/repo.git') == ''

# ==============================================================================
# Cache helpers
# ==============================================================================

class TestCachedHelpers:
    def test_cached_tag_to_sha_only_calls_ls_remote_once(self):
        calls = []
        def fake_ls_remote(*args):
            calls.append(args)
            return f'{SHA}\trefs/tags/v1.0.0\n'
        cache = gws.Cache(ls_remote=fake_ls_remote)
        gws.cached_tag_to_sha('owner/repo', 'v1.0.0', cache)
        gws.cached_tag_to_sha('owner/repo', 'v1.0.0', cache)
        assert len(calls) == 1

    def test_cached_tag_to_sha_returns_correct_value(self):
        cache = gws.Cache(ls_remote=lambda *a: f'{SHA2}\trefs/tags/v1.0.0^{{}}\n')
        assert gws.cached_tag_to_sha('owner/repo', 'v1.0.0', cache) == SHA2

    def test_cached_sha_to_tag_only_calls_ls_remote_once(self):
        calls = []
        def fake_ls_remote(*args):
            calls.append(args)
            return f'{SHA}\trefs/tags/v1.0.0\n'
        cache = gws.Cache(ls_remote=fake_ls_remote)
        gws.cached_sha_to_tag('owner/repo', SHA, cache)
        gws.cached_sha_to_tag('owner/repo', SHA, cache)
        assert len(calls) == 1

    def test_cached_latest_tag_only_calls_ls_remote_once(self):
        calls = []
        def fake_ls_remote(*args):
            calls.append(args)
            return 'sha1\trefs/tags/v1.0.0\n'
        cache = gws.Cache(ls_remote=fake_ls_remote)
        gws.cached_latest_tag('owner/repo', cache)
        gws.cached_latest_tag('owner/repo', cache)
        assert len(calls) == 1

    def test_different_repos_each_invoke_ls_remote(self):
        calls = []
        def fake_ls_remote(*args):
            calls.append(args)
            return 'sha1\trefs/tags/v1.0.0\n'
        cache = gws.Cache(ls_remote=fake_ls_remote)
        gws.cached_latest_tag('owner/repo1', cache)
        gws.cached_latest_tag('owner/repo2', cache)
        assert len(calls) == 2

    def test_cached_values_stored_in_cache(self):
        cache = gws.Cache(ls_remote=lambda *a: f'{SHA}\trefs/tags/v1.0.0\n')
        gws.cached_latest_tag('owner/repo', cache)
        assert 'owner/repo' in cache.latest


# ==============================================================================
# _find_format_violations / check_format
# ==============================================================================

class TestFindFormatViolations:
    def test_clean_action_no_violations(self, tmp_path):
        (tmp_path / 'ci.yml').write_text(
            f'      # https://github.com/owner/repo\n'
            f'      uses: owner/repo@{SHA} # v1.2.3\n'
        )
        assert gws._find_format_violations(tmp_path) == []

    def test_floating_tag_flagged_as_not_pinned(self, tmp_path):
        (tmp_path / 'ci.yml').write_text(
            '      # https://github.com/owner/repo\n'
            '      uses: owner/repo@v1\n'
        )
        violations = gws._find_format_violations(tmp_path)
        assert any('not pinned to a SHA1' in v for v in violations)

    def test_missing_version_comment_flagged(self, tmp_path):
        (tmp_path / 'ci.yml').write_text(
            f'      # https://github.com/owner/repo\n'
            f'      uses: owner/repo@{SHA}\n'
        )
        violations = gws._find_format_violations(tmp_path)
        assert any('missing inline version comment' in v for v in violations)

    def test_missing_url_comment_flagged(self, tmp_path):
        (tmp_path / 'ci.yml').write_text(
            f'      uses: owner/repo@{SHA} # v1.2.3\n'
        )
        violations = gws._find_format_violations(tmp_path)
        assert any('line above must be' in v for v in violations)

    def test_wrong_url_comment_flagged(self, tmp_path):
        (tmp_path / 'ci.yml').write_text(
            f'      # https://github.com/wrong/url\n'
            f'      uses: owner/repo@{SHA} # v1.2.3\n'
        )
        violations = gws._find_format_violations(tmp_path)
        assert any('line above must be' in v for v in violations)

    def test_violation_includes_filename_and_line_number(self, tmp_path):
        (tmp_path / 'ci.yml').write_text(
            f'      uses: owner/repo@{SHA} # v1.2.3\n'
        )
        violations = gws._find_format_violations(tmp_path)
        assert any('ci.yml:1:' in v for v in violations)

    def test_violations_from_multiple_files_all_reported(self, tmp_path):
        (tmp_path / 'a.yml').write_text(
            f'# https://github.com/owner/repo\nuses: owner/repo@{SHA} # v1.2.3\n'
        )
        (tmp_path / 'b.yml').write_text('uses: owner/repo@v1\n')
        violations = gws._find_format_violations(tmp_path)
        assert any('b.yml' in v for v in violations)

    def test_no_uses_lines_returns_no_violations(self, tmp_path):
        (tmp_path / 'ci.yml').write_text(
            'name: CI\non: push\njobs:\n  test:\n    runs-on: ubuntu-latest\n'
        )
        assert gws._find_format_violations(tmp_path) == []

    def test_empty_directory_returns_no_violations(self, tmp_path):
        assert gws._find_format_violations(tmp_path) == []


# ==============================================================================
# fix_file / fix_files
# ==============================================================================

class TestFixFile:
    def test_already_clean_returns_false(self, tmp_path):
        filepath = tmp_path / 'ci.yml'
        filepath.write_text(
            f'      # https://github.com/owner/repo\n'
            f'      uses: owner/repo@{SHA} # v1.2.3\n'
        )
        cache = gws.Cache(ls_remote=lambda *a: '')
        assert gws.fix_file(filepath, cache) is False

    def test_missing_url_comment_inserted(self, tmp_path):
        filepath = tmp_path / 'ci.yml'
        filepath.write_text(f'      uses: owner/repo@{SHA} # v1.2.3\n')
        cache = gws.Cache(ls_remote=lambda *a: '')
        assert gws.fix_file(filepath, cache) is True
        assert '# https://github.com/owner/repo' in filepath.read_text()

    def test_wrong_url_comment_corrected(self, tmp_path):
        filepath = tmp_path / 'ci.yml'
        filepath.write_text(
            f'      # https://github.com/wrong/url\n'
            f'      uses: owner/repo@{SHA} # v1.2.3\n'
        )
        cache = gws.Cache(ls_remote=lambda *a: '')
        assert gws.fix_file(filepath, cache) is True
        content = filepath.read_text()
        assert '# https://github.com/owner/repo' in content
        assert '# https://github.com/wrong/url' not in content

    def test_missing_version_comment_resolved_via_sha_to_tag(self, tmp_path):
        filepath = tmp_path / 'ci.yml'
        filepath.write_text(
            f'      # https://github.com/owner/repo\n'
            f'      uses: owner/repo@{SHA}\n'
        )
        cache = gws.Cache(ls_remote=lambda *a: '')
        cache.tag[f'owner/repo:{SHA}'] = 'v1.2.3'
        assert gws.fix_file(filepath, cache) is True
        assert '# v1.2.3' in filepath.read_text()

    def test_floating_tag_resolved_to_sha_and_semver(self, tmp_path):
        filepath = tmp_path / 'ci.yml'
        filepath.write_text(
            f'      # https://github.com/owner/repo\n'
            f'      uses: owner/repo@v1\n'
        )
        cache = gws.Cache(ls_remote=lambda *a: '')
        cache.sha['owner/repo:v1'] = SHA
        cache.tag[f'owner/repo:{SHA}'] = 'v1.2.3'
        assert gws.fix_file(filepath, cache) is True
        assert f'owner/repo@{SHA} # v1.2.3' in filepath.read_text()

    def test_unresolvable_ref_prints_warning_and_leaves_file_unchanged(self, tmp_path, capsys):
        filepath = tmp_path / 'ci.yml'
        original = '      uses: owner/repo@unknown-branch\n'
        filepath.write_text(original)
        cache = gws.Cache(ls_remote=lambda *a: '')
        result = gws.fix_file(filepath, cache)
        assert result is False
        assert 'warning' in capsys.readouterr().err

    def test_non_action_lines_preserved(self, tmp_path):
        filepath = tmp_path / 'ci.yml'
        original = 'name: CI\nruns-on: ubuntu-latest\n'
        filepath.write_text(original)
        cache = gws.Cache(ls_remote=lambda *a: '')
        gws.fix_file(filepath, cache)
        assert filepath.read_text() == original

    def test_fix_files_all_clean_prints_no_violations(self, tmp_path, capsys):
        (tmp_path / 'ci.yml').write_text(
            f'      # https://github.com/owner/repo\n'
            f'      uses: owner/repo@{SHA} # v1.2.3\n'
        )
        cache = gws.Cache(ls_remote=lambda *a: '')
        gws.fix_files(tmp_path, cache)
        assert 'no violations to fix' in capsys.readouterr().out

    def test_fix_files_modified_file_reported(self, tmp_path, capsys):
        (tmp_path / 'ci.yml').write_text(
            f'      uses: owner/repo@{SHA} # v1.2.3\n'
        )
        cache = gws.Cache(ls_remote=lambda *a: '')
        gws.fix_files(tmp_path, cache)
        assert 'fixed: ci.yml' in capsys.readouterr().out

    def test_non_url_preceding_line_inserts_url_comment(self, tmp_path):
        # When `out` is non-empty but its last entry is not any URL comment
        # (doesn't match `# https://github.com/`), fix_file must append the
        # url comment before the uses: line and set modified = True
        # (lines 366-367).
        filepath = tmp_path / 'ci.yml'
        filepath.write_text(
            f'name: CI\n'
            f'      uses: owner/repo@{SHA} # v1.2.3\n'
        )
        cache = gws.Cache(ls_remote=lambda *a: '')
        assert gws.fix_file(filepath, cache) is True
        lines = filepath.read_text().splitlines()
        url_idx  = next(i for i, l in enumerate(lines) if '# https://github.com/owner/repo' in l)
        uses_idx = next(i for i, l in enumerate(lines) if 'uses:' in l)
        assert url_idx == uses_idx - 1


# ==============================================================================
# update_files / _scan_uses_lines
# ==============================================================================

class TestScanUsesLines:
    def test_yields_repo_sha_tag_from_well_formed_line(self, tmp_path):
        (tmp_path / 'ci.yml').write_text(f'      uses: owner/repo@{SHA} # v1.2.3\n')
        assert list(gws._scan_uses_lines(tmp_path)) == [('owner/repo', SHA, 'v1.2.3')]

    def test_floating_tag_not_yielded(self, tmp_path):
        (tmp_path / 'ci.yml').write_text('      uses: owner/repo@v1\n')
        assert list(gws._scan_uses_lines(tmp_path)) == []

    def test_deduplicates_same_action_across_files(self, tmp_path):
        content = f'      uses: owner/repo@{SHA} # v1.2.3\n'
        (tmp_path / 'a.yml').write_text(content)
        (tmp_path / 'b.yml').write_text(content)
        assert list(gws._scan_uses_lines(tmp_path)) == [('owner/repo', SHA, 'v1.2.3')]

    def test_different_actions_both_returned(self, tmp_path):
        (tmp_path / 'ci.yml').write_text(
            f'      uses: owner/repo1@{SHA} # v1.0.0\n'
            f'      uses: owner/repo2@{SHA2} # v2.0.0\n'
        )
        results = list(gws._scan_uses_lines(tmp_path))
        assert len(results) == 2

    def test_empty_directory_yields_nothing(self, tmp_path):
        assert list(gws._scan_uses_lines(tmp_path)) == []


class TestUpdateFiles:
    def test_outdated_action_replaced_in_file(self, tmp_path):
        (tmp_path / 'ci.yml').write_text(
            f'      # https://github.com/owner/repo\n'
            f'      uses: owner/repo@{SHA} # v1.0.0\n'
        )
        cache = gws.Cache(ls_remote=lambda *a: (
            f'{SHA}\trefs/tags/v1.0.0\n'
            f'{SHA2}\trefs/tags/v2.0.0\n'
        ))
        cache.sha['owner/repo:v2.0.0'] = SHA2
        gws.update_files(tmp_path, cache)
        assert f'owner/repo@{SHA2} # v2.0.0' in (tmp_path / 'ci.yml').read_text()

    def test_current_action_unchanged(self, tmp_path):
        (tmp_path / 'ci.yml').write_text(
            f'      uses: owner/repo@{SHA} # v1.0.0\n'
        )
        cache = gws.Cache(ls_remote=lambda *a: f'{SHA}\trefs/tags/v1.0.0\n')
        gws.update_files(tmp_path, cache)
        assert f'owner/repo@{SHA} # v1.0.0' in (tmp_path / 'ci.yml').read_text()

    def test_unresolvable_latest_tag_prints_error(self, tmp_path, capsys):
        (tmp_path / 'ci.yml').write_text(f'      uses: owner/repo@{SHA} # v1.0.0\n')
        cache = gws.Cache(ls_remote=lambda *a: '')
        gws.update_files(tmp_path, cache)
        assert 'could not resolve latest version' in capsys.readouterr().out

    def test_unresolvable_new_sha_prints_error(self, tmp_path, capsys):
        (tmp_path / 'ci.yml').write_text(f'      uses: owner/repo@{SHA} # v1.0.0\n')
        # latest resolves to v2.0.0 but SHA lookup fails
        cache = gws.Cache(ls_remote=lambda *a: (
            f'{SHA}\trefs/tags/v1.0.0\n'
            f'{SHA2}\trefs/tags/v2.0.0\n'
        ))
        # Override tag-to-sha so it returns empty for v2.0.0
        cache.sha['owner/repo:v2.0.0'] = ''
        gws.update_files(tmp_path, cache)
        assert 'could not resolve SHA' in capsys.readouterr().out

    def test_all_up_to_date_message_printed(self, tmp_path, capsys):
        (tmp_path / 'ci.yml').write_text(f'      uses: owner/repo@{SHA} # v1.0.0\n')
        cache = gws.Cache(ls_remote=lambda *a: f'{SHA}\trefs/tags/v1.0.0\n')
        gws.update_files(tmp_path, cache)
        assert 'all actions already up to date' in capsys.readouterr().out


# ==============================================================================
# _parse_workflow_files
# ==============================================================================

class TestParseWorkflowFiles:
    def _make_dirs(self, tmp_path):
        wf  = tmp_path / 'workflows'
        sc  = tmp_path / 'scripts'
        wf.mkdir()
        sc.mkdir()
        return wf, sc

    def test_valid_bash_step_creates_script_and_counts_it(self, tmp_path):
        wf, sc = self._make_dirs(tmp_path)
        (wf / 'ci.yml').write_text(
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      - run: echo hello\n'
        )
        results = gws._parse_workflow_files(wf, sc)
        assert results[0]['scripts'] == 1
        assert results[0]['errors'] == []
        assert len(list(sc.glob('*.sh'))) == 1

    def test_script_has_shebang(self, tmp_path):
        wf, sc = self._make_dirs(tmp_path)
        (wf / 'ci.yml').write_text(
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      - run: echo hello\n'
        )
        gws._parse_workflow_files(wf, sc)
        script = list(sc.glob('*.sh'))[0]
        assert script.read_text().startswith('#!/bin/bash\n')

    def test_ghas_expressions_replaced_in_script(self, tmp_path):
        wf, sc = self._make_dirs(tmp_path)
        (wf / 'ci.yml').write_text(
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      - run: echo ${{ github.token }}\n'
        )
        gws._parse_workflow_files(wf, sc)
        content = list(sc.glob('*.sh'))[0].read_text()
        assert '${{ github.token }}' not in content
        assert '${GHAS_EXPR}' in content

    def test_step_without_run_not_extracted(self, tmp_path):
        wf, sc = self._make_dirs(tmp_path)
        (wf / 'ci.yml').write_text(
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            f'      - uses: owner/repo@{SHA}\n'
        )
        results = gws._parse_workflow_files(wf, sc)
        assert results[0]['scripts'] == 0
        assert list(sc.glob('*.sh')) == []

    def test_non_checkable_shell_not_extracted(self, tmp_path):
        wf, sc = self._make_dirs(tmp_path)
        (wf / 'ci.yml').write_text(
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      - run: Write-Host hello\n'
            '        shell: pwsh\n'
        )
        results = gws._parse_workflow_files(wf, sc)
        assert results[0]['scripts'] == 0

    def test_invalid_shell_records_step_error(self, tmp_path):
        wf, sc = self._make_dirs(tmp_path)
        (wf / 'ci.yml').write_text(
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      - run: echo hello\n'
            '        shell: zsh\n'
        )
        results = gws._parse_workflow_files(wf, sc)
        steps = results[0]['jobs'][0]['steps']
        assert any('invalid shell' in s.get('error', '') for s in steps)

    def test_invalid_yaml_records_error(self, tmp_path):
        wf, sc = self._make_dirs(tmp_path)
        (wf / 'ci.yml').write_text('key: [unclosed bracket\n')
        results = gws._parse_workflow_files(wf, sc)
        assert any('invalid YAML' in e for e in results[0]['errors'])

    def test_missing_jobs_key_records_error(self, tmp_path):
        wf, sc = self._make_dirs(tmp_path)
        (wf / 'ci.yml').write_text('name: CI\n')
        results = gws._parse_workflow_files(wf, sc)
        assert any('missing "jobs"' in e for e in results[0]['errors'])

    def test_jobs_not_dict_records_error(self, tmp_path):
        wf, sc = self._make_dirs(tmp_path)
        (wf / 'ci.yml').write_text('jobs:\n  - item\n')
        results = gws._parse_workflow_files(wf, sc)
        assert any('"jobs" is not an object' in e for e in results[0]['errors'])

    def test_root_not_object_records_error(self, tmp_path):
        wf, sc = self._make_dirs(tmp_path)
        (wf / 'ci.yml').write_text('- item1\n- item2\n')
        results = gws._parse_workflow_files(wf, sc)
        assert any('root node is not an object' in e for e in results[0]['errors'])

    def test_job_not_object_records_job_error(self, tmp_path):
        wf, sc = self._make_dirs(tmp_path)
        (wf / 'ci.yml').write_text('jobs:\n  build: "not an object"\n')
        results = gws._parse_workflow_files(wf, sc)
        job_errors = results[0]['jobs'][0]['errors']
        assert any('"build" is not an object' in e for e in job_errors)

    def test_steps_not_list_records_job_error(self, tmp_path):
        wf, sc = self._make_dirs(tmp_path)
        (wf / 'ci.yml').write_text('jobs:\n  build:\n    steps: "not a list"\n')
        results = gws._parse_workflow_files(wf, sc)
        job_errors = results[0]['jobs'][0]['errors']
        assert any('"steps" is not a list' in e for e in job_errors)

    def test_step_not_object_records_step_error(self, tmp_path):
        wf, sc = self._make_dirs(tmp_path)
        (wf / 'ci.yml').write_text('jobs:\n  build:\n    steps:\n      - "not an object"\n')
        results = gws._parse_workflow_files(wf, sc)
        steps = results[0]['jobs'][0]['steps']
        assert any('is not an object' in s.get('error', '') for s in steps)

    def test_job_missing_steps_records_job_error(self, tmp_path):
        wf, sc = self._make_dirs(tmp_path)
        (wf / 'ci.yml').write_text('jobs:\n  build:\n    runs-on: ubuntu-latest\n')
        results = gws._parse_workflow_files(wf, sc)
        job_errors = results[0]['jobs'][0]['errors']
        assert any('missing "steps"' in e for e in job_errors)

    def test_empty_directory_returns_empty_list(self, tmp_path):
        wf, sc = self._make_dirs(tmp_path)
        assert gws._parse_workflow_files(wf, sc) == []

    def test_script_filename_encodes_job_and_step_index(self, tmp_path):
        wf, sc = self._make_dirs(tmp_path)
        (wf / 'ci.yml').write_text(
            'jobs:\n'
            '  my-job:\n'
            '    steps:\n'
            '      - run: echo first\n'
            '      - run: echo second\n'
        )
        gws._parse_workflow_files(wf, sc)
        names = sorted(p.name for p in sc.glob('*.sh'))
        assert names[0].endswith('step00.sh')
        assert names[1].endswith('step01.sh')


# ==============================================================================
# _parse_shellcheck_output
# ==============================================================================

class TestParseShellcheckOutput:
    def test_empty_output_returns_empty_dict(self):
        assert gws._parse_shellcheck_output('') == {}

    def test_single_error_parsed(self):
        output = (
            'In script.sh line 3:\n'
            'echo foo\n'
            '     ^-- SC2148: Tips depend on target shell.\n'
        )
        result = gws._parse_shellcheck_output(output)
        assert 'script.sh' in result
        assert 'line 3' in result['script.sh']

    def test_error_content_captured(self):
        output = (
            'In script.sh line 5:\n'
            'bad_command --arg\n'
            '             ^-- SC2154: bad_command is referenced but not assigned.\n'
        )
        result = gws._parse_shellcheck_output(output)
        assert 'SC2154' in result['script.sh']['line 5']

    def test_multiple_errors_same_file(self):
        output = (
            'In script.sh line 3:\n'
            'echo foo\n'
            '     ^-- SC2148: first error\n'
            'In script.sh line 5:\n'
            'echo bar\n'
            '     ^-- SC2154: second error\n'
        )
        result = gws._parse_shellcheck_output(output)
        assert len(result['script.sh']) == 2
        assert 'line 3' in result['script.sh']
        assert 'line 5' in result['script.sh']

    def test_multiple_files(self):
        output = (
            'In a.sh line 1:\n'
            'error in a\n'
            'In b.sh line 2:\n'
            'error in b\n'
        )
        result = gws._parse_shellcheck_output(output)
        assert 'a.sh' in result
        assert 'b.sh' in result

    def test_lines_before_first_file_header_ignored(self):
        output = (
            'some preamble line\n'
            'In script.sh line 1:\n'
            'echo x\n'
        )
        result = gws._parse_shellcheck_output(output)
        assert 'script.sh' in result

# ==============================================================================
# _run_shellcheck
# ==============================================================================

class TestRunShellcheck:
    def test_returns_empty_dict_when_no_scripts_exist(self, tmp_path, monkeypatch):
        calls = []

        def fake_run(cmd, **kwargs):
            calls.append((cmd, kwargs))

            class Result:
                stdout = ''

            return Result()

        monkeypatch.setattr(gws.subprocess, 'run', fake_run)

        assert gws._run_shellcheck(tmp_path) == {}
        assert calls == []

    def test_runs_shellcheck_directly_with_rcfile_and_scripts(self, tmp_path, monkeypatch):
        calls = []

        (tmp_path / 'script.sh').write_text('#!/bin/bash\necho hello\n')
        monkeypatch.setattr(gws, 'ROOT_DIR', tmp_path)

        def fake_run(cmd, **kwargs):
            calls.append((cmd, kwargs))

            class Result:
                stdout = ''

            return Result()

        monkeypatch.setattr(gws.subprocess, 'run', fake_run)

        assert gws._run_shellcheck(tmp_path) == {}

        cmd, kwargs = calls[0]
        assert cmd == [
            'shellcheck',
            '--rcfile=dev-tools/.shellcheckrc',
            str(tmp_path / 'script.sh'),
        ]
        assert kwargs['cwd'] == tmp_path
        assert kwargs['stdout'] == gws.subprocess.PIPE
        assert kwargs['stderr'] == gws.subprocess.STDOUT
        assert kwargs['text'] is True
        assert kwargs['check'] is False

    def test_runs_shellcheck_with_all_scripts_sorted_by_name(self, tmp_path, monkeypatch):
        calls = []

        (tmp_path / 'b.sh').write_text('#!/bin/bash\necho b\n')
        (tmp_path / 'a.sh').write_text('#!/bin/bash\necho a\n')
        monkeypatch.setattr(gws, 'ROOT_DIR', tmp_path)

        def fake_run(cmd, **kwargs):
            calls.append(cmd)

            class Result:
                stdout = ''

            return Result()

        monkeypatch.setattr(gws.subprocess, 'run', fake_run)

        gws._run_shellcheck(tmp_path)

        assert calls[0] == [
            'shellcheck',
            '--rcfile=dev-tools/.shellcheckrc',
            str(tmp_path / 'a.sh'),
            str(tmp_path / 'b.sh'),
        ]

    def test_returns_parsed_shellcheck_output(self, tmp_path, monkeypatch):
        (tmp_path / 'script.sh').write_text('#!/bin/bash\necho "$foo"\n')
        monkeypatch.setattr(gws, 'ROOT_DIR', tmp_path)

        def fake_run(cmd, **kwargs):
            class Result:
                stdout = (
                    'In script.sh line 2:\n'
                    'echo "$foo"\n'
                    '      ^-- SC2154: foo is referenced but not assigned.\n'
                )

            return Result()

        monkeypatch.setattr(gws.subprocess, 'run', fake_run)

        result = gws._run_shellcheck(tmp_path)

        assert 'script.sh' in result
        assert 'line 2' in result['script.sh']
        assert 'SC2154' in result['script.sh']['line 2']

# ==============================================================================
# validate_workflows
# ==============================================================================

class TestValidateWorkflows:
    def _no_shellcheck(self, _):
        return {}

    def test_valid_file_without_scripts_returns_true(self, tmp_path):
        (tmp_path / 'ci.yml').write_text(
            f'jobs:\n'
            f'  build:\n'
            f'    steps:\n'
            f'      - uses: owner/repo@{SHA}\n'
        )
        assert gws.validate_workflows(tmp_path, self._no_shellcheck) is True

    def test_valid_file_with_clean_script_returns_true(self, tmp_path):
        (tmp_path / 'ci.yml').write_text(
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      - run: echo hello\n'
        )
        assert gws.validate_workflows(tmp_path, self._no_shellcheck) is True

    def test_shellcheck_errors_returns_false(self, tmp_path):
        (tmp_path / 'ci.yml').write_text(
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      - name: Check\n'
            '        run: echo hello\n'
        )
        def fake_shellcheck(tmp_dir):
            name = list(tmp_dir.glob('*.sh'))[0].name
            return {name: {'line 2': 'echo hello\n^-- SC2148 error'}}
        assert gws.validate_workflows(tmp_path, fake_shellcheck) is False

    def test_invalid_yaml_returns_false(self, tmp_path):
        (tmp_path / 'ci.yml').write_text('key: [bad yaml\n')
        assert gws.validate_workflows(tmp_path, self._no_shellcheck) is False

    def test_missing_jobs_key_returns_false(self, tmp_path):
        (tmp_path / 'ci.yml').write_text('name: CI\n')
        assert gws.validate_workflows(tmp_path, self._no_shellcheck) is False

    def test_shellcheck_not_called_when_no_scripts(self, tmp_path):
        called = []
        def tracking_shellcheck(p):
            called.append(True)
            return {}
        (tmp_path / 'ci.yml').write_text(
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      - name: No run key here\n'
        )
        gws.validate_workflows(tmp_path, tracking_shellcheck)
        assert called == []

    def test_invalid_shell_in_step_returns_false(self, tmp_path):
        (tmp_path / 'ci.yml').write_text(
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      - run: echo hello\n'
            '        shell: zsh\n'
        )
        assert gws.validate_workflows(tmp_path, self._no_shellcheck) is False


# ==============================================================================
# _report_validation_results
# ==============================================================================

def _make_result(file='ci.yml', file_errors=None, jobs=None):
    return {
        'file': file,
        'errors': file_errors or [],
        'jobs': jobs or [],
    }

def _make_job(name='build', errors=None, steps=None):
    return {'name': name, 'errors': errors or [], 'steps': steps or []}

def _make_step(name='step', script=None, error=None):
    s = {'name': name}
    if script is not None:
        s['script'] = script
    if error is not None:
        s['error'] = error
    return s


class TestReportValidationResults:
    def test_job_errors_prints_job_error_and_returns_false(self, capsys):
        result = _make_result(jobs=[
            _make_job(errors=['"build" is not an object']),
        ])
        ok = gws._report_validation_results([result], {})
        assert ok is False
        out = capsys.readouterr().out
        assert 'job: build' in out
        assert '"build" is not an object' in out

    def test_job_errors_prints_filename_once(self, capsys):
        result = _make_result(jobs=[
            _make_job(errors=['err1', 'err2']),
        ])
        gws._report_validation_results([result], {})
        out = capsys.readouterr().out
        assert out.count('ci.yml') == 1

    def test_step_without_script_key_is_skipped(self, capsys):
        # A step with no 'error' and no 'script' (e.g. an action `uses:` step)
        # should be silently skipped and not affect the ok result.
        result = _make_result(jobs=[
            _make_job(steps=[_make_step(name='Checkout')]),
        ])
        ok = gws._report_validation_results([result], {})
        assert ok is True
        out = capsys.readouterr().out
        assert 'structure valid' in out


# ==============================================================================
# check_format
# ==============================================================================
#
# check_format(workflows_dir) calls _find_format_violations internally, prints
# each violation prefixed with two spaces, and returns True when there are none.
# Tests should use tmp_path to create real .yml files rather than mocking
# _find_format_violations, so that the print loop and return value are both
# exercised through the public surface.

class TestCheckFormat:
    def test_no_violations_returns_true(self, tmp_path):
        # A well-formed workflow (no `uses:` lines) should produce no violations
        # and return True without printing anything.
        (tmp_path / 'ci.yml').write_text(
            'name: CI\non: push\njobs:\n  test:\n    runs-on: ubuntu-latest\n'
        )
        assert gws.check_format(tmp_path) is True

    def test_violations_returns_false(self, tmp_path):
        # A workflow with a floating tag (e.g. `uses: owner/repo@v1`) should
        # produce at least one violation and return False.
        (tmp_path / 'ci.yml').write_text('      uses: owner/repo@v1\n')
        assert gws.check_format(tmp_path) is False

    def test_violations_are_printed(self, tmp_path, capsys):
        # Each violation string returned by _find_format_violations must appear
        # in stdout, prefixed with two spaces.
        (tmp_path / 'ci.yml').write_text(f'      uses: owner/repo@{SHA} # v1.2.3\n')
        gws.check_format(tmp_path)
        lines = capsys.readouterr().out.splitlines()
        assert any(line.startswith('  ') and 'ci.yml' in line for line in lines)


# ==============================================================================
# fix_file — first-line edge case
# ==============================================================================
#
# When the `uses:` line is the very first line in the file (out == []), the
# else-branch at line 368-370 runs: it appends the url_comment with no prior
# line to check, so modified must become True and the url comment must be
# inserted before the uses line.
# The existing tests only cover files where at least one non-uses line precedes
# the first `uses:` line, so this branch (lines 366-367) is never reached.

class TestFixFileFirstLine:
    def test_uses_as_first_line_inserts_url_comment(self, tmp_path):
        # File starts directly with `uses: owner/repo@<sha> # vX.Y.Z` — no
        # preceding content at all. fix_file must insert the url comment before
        # it and return True.
        filepath = tmp_path / 'ci.yml'
        filepath.write_text(f'uses: owner/repo@{SHA} # v1.2.3\n')
        cache = gws.Cache(ls_remote=lambda *a: '')
        gws.fix_file(filepath, cache)
        lines = filepath.read_text().splitlines()
        url_idx  = next(i for i, l in enumerate(lines) if '# https://github.com/owner/repo' in l)
        uses_idx = next(i for i, l in enumerate(lines) if 'uses:' in l)
        assert url_idx == uses_idx - 1

    def test_uses_as_first_line_returns_modified_true(self, tmp_path):
        # Same setup as above; just verifies the True return value explicitly,
        # as the caller (fix_files) uses it to decide whether to report a change.
        filepath = tmp_path / 'ci.yml'
        filepath.write_text(f'uses: owner/repo@{SHA} # v1.2.3\n')
        cache = gws.Cache(ls_remote=lambda *a: '')
        assert gws.fix_file(filepath, cache) is True


# ==============================================================================
# main
# ==============================================================================
#
# main() reads sys.argv[1:], so tests should monkeypatch sys.argv.
# It calls sys.exit(), so tests should use pytest.raises(SystemExit).
# It calls resolve_workflows_dir which hits the filesystem; use tmp_path and
# monkeypatch sys.argv to pass the directory explicitly so no fallback is needed.
# Network calls (cached_latest_tag) must be patched via monkeypatch to avoid
# real git ls-remote calls; patch gws.Cache so its ls_remote returns
# controlled output.
#
# Sections in main (in order):
#   1. parse_args errors  → prints to stderr, sys.exit(1)
#   2. --help             → prints help, sys.exit(0)
#   3. resolve_workflows_dir error → prints to stderr, sys.exit(1)
#   4. --fix              → calls fix_files (prints "Fixing:" section)
#   5. --update           → calls update_files (prints "Updating:" section)
#   6. Format check       → always runs, prints "Format:" section
#   7. Lint               → always runs, prints "Lint:" section
#   8. Updates loop       → iterates _scan_uses_lines; up-to-date / outdated /
#                           unresolvable branches each print a different line
#   9. Summary line       → always printed; includes "up to date", may include
#                           "format violations found", "lint errors found",
#                           "outdated", "resolution error(s)"
#  10. sys.exit(1)        → only when format_ok=False OR validate_ok=False OR
#                           outdated>0 OR errors>0

class TestMain:
    def _clean_workflow(self, tmp_path):
        """Write a fully-pinned, no-script, lint-valid workflow and return the dir.

        Uses the verbose step form (`-` on its own line, `uses:` indented below)
        so that ACTION_RE matches the `uses:` line while the YAML is structurally
        valid (jobs → build → steps as a list).
        """
        (tmp_path / 'ci.yml').write_text(
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      -\n'
            f'        # https://github.com/owner/repo\n'
            f'        uses: owner/repo@{SHA} # v1.0.0\n'
        )
        return tmp_path

    def test_unknown_option_exits_1(self, monkeypatch, capsys):
        # sys.argv contains an unknown flag → sys.exit(1), error on stderr.
        monkeypatch.setattr(sys, 'argv', ['prog', '--bad-flag'])
        with pytest.raises(SystemExit) as exc:
            gws.main()
        assert exc.value.code == 1
        assert 'unknown option' in capsys.readouterr().err

    def test_help_exits_0(self, monkeypatch, capsys):
        # sys.argv contains --help → sys.exit(0), help text on stdout.
        monkeypatch.setattr(sys, 'argv', ['prog', '--help'])
        with pytest.raises(SystemExit) as exc:
            gws.main()
        assert exc.value.code == 0
        assert 'Usage' in capsys.readouterr().out

    def test_missing_workflows_dir_exits_1(self, monkeypatch, capsys):
        # sys.argv passes a non-existent directory → sys.exit(1), error on stderr.
        monkeypatch.setattr(sys, 'argv', ['prog', '/nonexistent/dir/zzzzz'])
        with pytest.raises(SystemExit) as exc:
            gws.main()
        assert exc.value.code == 1
        assert 'directory not found' in capsys.readouterr().err

    def test_clean_run_exits_0(self, monkeypatch, tmp_path, capsys):
        # Workflow dir contains a valid, fully-pinned workflow with no shell
        # scripts. Default run (no --report-outdated) exits 0 without network calls.
        self._clean_workflow(tmp_path)
        monkeypatch.setattr(sys, 'argv', ['prog', str(tmp_path)])
        gws.main()  # clean run — no SystemExit raised
        out = capsys.readouterr().out
        assert 'all actions properly formatted' in out

    def test_format_violation_exits_1(self, monkeypatch, tmp_path, capsys):
        # Workflow with a floating tag → format check fails → sys.exit(1).
        # Uses verbose step form so ACTION_RE matches the `uses:` line.
        # Summary line must contain "format violations found".
        (tmp_path / 'ci.yml').write_text(
            'jobs:\n  build:\n    steps:\n      -\n        uses: owner/repo@v1\n'
        )
        monkeypatch.setattr(gws, '_ls_remote', lambda *a: '')
        monkeypatch.setattr(sys, 'argv', ['prog', str(tmp_path)])
        with pytest.raises(SystemExit) as exc:
            gws.main()
        assert exc.value.code == 1
        assert 'format violations found' in capsys.readouterr().out

    def test_lint_error_exits_1(self, monkeypatch, tmp_path, capsys):
        # Workflow with missing jobs key → lint fails → sys.exit(1).
        # Summary must contain "lint errors found".
        (tmp_path / 'ci.yml').write_text('name: CI\n')
        monkeypatch.setattr(gws, '_ls_remote', lambda *a: '')
        monkeypatch.setattr(sys, 'argv', ['prog', str(tmp_path)])
        with pytest.raises(SystemExit) as exc:
            gws.main()
        assert exc.value.code == 1
        assert 'lint errors found' in capsys.readouterr().out

    def test_outdated_action_exits_1(self, monkeypatch, tmp_path, capsys):
        # --report-outdated: workflow pinned to an old SHA/tag while a newer tag
        # exists → updates loop prints "⚠ update available" → sys.exit(1).
        # Summary must contain "outdated".
        self._clean_workflow(tmp_path)
        monkeypatch.setattr(gws, '_ls_remote', lambda *a: (
            f'{SHA}\trefs/tags/v1.0.0\n'
            f'{SHA2}\trefs/tags/v2.0.0\n'
        ))
        monkeypatch.setattr(sys, 'argv', ['prog', '--report-outdated', str(tmp_path)])
        with pytest.raises(SystemExit) as exc:
            gws.main()
        assert exc.value.code == 1
        assert 'outdated' in capsys.readouterr().out

    def test_resolution_error_exits_1(self, monkeypatch, tmp_path, capsys):
        # --report-outdated: workflow has a pinned action but ls_remote returns
        # nothing → latest tag unresolvable → sys.exit(1). Summary must contain
        # "resolution error".
        self._clean_workflow(tmp_path)
        monkeypatch.setattr(gws, '_ls_remote', lambda *a: '')
        monkeypatch.setattr(sys, 'argv', ['prog', '--report-outdated', str(tmp_path)])
        with pytest.raises(SystemExit) as exc:
            gws.main()
        assert exc.value.code == 1
        assert 'resolution error' in capsys.readouterr().out

    def test_fix_format_flag_prints_fixing_section(self, monkeypatch, tmp_path, capsys):
        # --fix-format is passed → stdout contains "Fixing:" before the format section.
        self._clean_workflow(tmp_path)
        monkeypatch.setattr(sys, 'argv', ['prog', '--fix-format', str(tmp_path)])
        gws.main()
        assert 'Fixing:' in capsys.readouterr().out

    def test_update_flag_prints_updating_section(self, monkeypatch, tmp_path, capsys):
        # --update is passed → stdout contains "Updating:" before the format section.
        self._clean_workflow(tmp_path)
        monkeypatch.setattr(gws, '_ls_remote', lambda *a: f'{SHA}\trefs/tags/v1.0.0\n')
        monkeypatch.setattr(sys, 'argv', ['prog', '--update', str(tmp_path)])
        gws.main()
        assert 'Updating:' in capsys.readouterr().out

    def test_duplicate_repo_tag_pair_skipped(self, monkeypatch, tmp_path, capsys):
        # --report-outdated: when two `uses:` lines reference the same (repo, tag)
        # but different SHAs, the seen_repo_tag guard in main must skip the second
        # via `continue`, so the updates section prints exactly one line for that repo.
        (tmp_path / 'ci.yml').write_text(
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      -\n'
            f'        # https://github.com/owner/repo\n'
            f'        uses: owner/repo@{SHA} # v1.0.0\n'
            '      -\n'
            f'        # https://github.com/owner/repo\n'
            f'        uses: owner/repo@{SHA2} # v1.0.0\n'
        )
        monkeypatch.setattr(gws, '_ls_remote', lambda *a: f'{SHA}\trefs/tags/v1.0.0\n')
        monkeypatch.setattr(sys, 'argv', ['prog', '--report-outdated', str(tmp_path)])
        gws.main()
        out = capsys.readouterr().out
        assert out.count('owner/repo') == 1


# ==============================================================================
# main — --report-outdated behaviour
# ==============================================================================

class TestMainReportOutdated:
    def _clean_workflow(self, tmp_path):
        (tmp_path / 'ci.yml').write_text(
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      -\n'
            f'        # https://github.com/owner/repo\n'
            f'        uses: owner/repo@{SHA} # v1.0.0\n'
        )
        return tmp_path

    def test_default_skips_updates_check(self, monkeypatch, tmp_path):
        # Without --report-outdated, cached_latest_tag must never be called.
        self._clean_workflow(tmp_path)
        called = []
        monkeypatch.setattr(gws, 'cached_latest_tag', lambda *a: called.append(a) or 'v1.0.0')
        monkeypatch.setattr(sys, 'argv', ['prog', str(tmp_path)])
        gws.main()
        assert called == []

    def test_report_outdated_runs_updates_check(self, monkeypatch, tmp_path):
        # With --report-outdated, cached_latest_tag must be called at least once.
        self._clean_workflow(tmp_path)
        called = []
        monkeypatch.setattr(gws, 'cached_latest_tag', lambda repo, cache: called.append(repo) or 'v1.0.0')
        monkeypatch.setattr(sys, 'argv', ['prog', '--report-outdated', str(tmp_path)])
        gws.main()
        assert len(called) >= 1

    def test_default_exits_0_when_clean(self, monkeypatch, tmp_path):
        # Clean workflow, no --report-outdated → exits 0 without any network call.
        self._clean_workflow(tmp_path)
        monkeypatch.setattr(sys, 'argv', ['prog', str(tmp_path)])
        gws.main()  # must not raise SystemExit

    def test_default_exits_1_on_format_violation(self, monkeypatch, tmp_path):
        # Format violation → exits 1 even without --report-outdated.
        (tmp_path / 'ci.yml').write_text(
            'jobs:\n  build:\n    steps:\n      -\n        uses: owner/repo@v1\n'
        )
        monkeypatch.setattr(sys, 'argv', ['prog', str(tmp_path)])
        with pytest.raises(SystemExit) as exc:
            gws.main()
        assert exc.value.code == 1

    def test_report_outdated_exits_1_when_outdated(self, monkeypatch, tmp_path):
        # --report-outdated with a newer version available → exits 1.
        self._clean_workflow(tmp_path)
        monkeypatch.setattr(
            gws, '_ls_remote',
            lambda *a: f'{SHA}\trefs/tags/v1.0.0\n{SHA2}\trefs/tags/v2.0.0\n',
        )
        monkeypatch.setattr(sys, 'argv', ['prog', '--report-outdated', str(tmp_path)])
        with pytest.raises(SystemExit) as exc:
            gws.main()
        assert exc.value.code == 1

    def test_default_summary_omits_updates_section(self, monkeypatch, tmp_path, capsys):
        # Without --report-outdated, the "Updates:" heading must not appear in output.
        self._clean_workflow(tmp_path)
        monkeypatch.setattr(sys, 'argv', ['prog', str(tmp_path)])
        gws.main()
        assert 'Updates:' not in capsys.readouterr().out

    def test_report_outdated_summary_includes_up_to_date(self, monkeypatch, tmp_path, capsys):
        # With --report-outdated and a current action, summary includes "up to date".
        self._clean_workflow(tmp_path)
        monkeypatch.setattr(gws, '_ls_remote', lambda *a: f'{SHA}\trefs/tags/v1.0.0\n')
        monkeypatch.setattr(sys, 'argv', ['prog', '--report-outdated', str(tmp_path)])
        gws.main()
        assert 'up to date' in capsys.readouterr().out
