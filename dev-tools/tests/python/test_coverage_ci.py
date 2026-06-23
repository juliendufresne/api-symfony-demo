import io
import json
import pytest
import xml.etree.ElementTree as ET
import coverage_ci as ci


# ── XML helpers ─────────────────────────────────────────────────────────────────

def make_xml(line_rate="1.0", lines_covered="7", lines_valid="7", classes=""):
    return (
        f'<?xml version="1.0" ?>'
        f'<coverage line-rate="{line_rate}" lines-covered="{lines_covered}" lines-valid="{lines_valid}">'
        f"<packages><package name=\"app\"><classes>{classes}</classes></package></packages>"
        f"</coverage>"
    )


def make_class(name, filename, methods_xml="", lines_xml=""):
    return f'<class name="{name}" filename="{filename}">{methods_xml}{lines_xml}</class>'


def make_method(name, line_hits):
    inner = "".join(f'<line number="{n}" hits="{h}"/>' for n, h in line_hits)
    return f'<method name="{name}"><lines>{inner}</lines></method>'


def make_methods(*method_strs):
    return f"<methods>{''.join(method_strs)}</methods>"


def make_lines(*pairs):
    inner = "".join(f'<line number="{n}" hits="{h}"/>' for n, h in pairs)
    return f"<lines>{inner}</lines>"


HANDLER_XML = make_xml(
    line_rate="1.0",
    lines_covered="7",
    lines_valid="7",
    classes=make_class(
        "Handler",
        "HealthCheck/Application/Handler.php",
        methods_xml=make_methods(
            make_method("__construct", [(13, 1)]),
            make_method("__invoke", [(17, 1), (18, 1), (19, 1), (20, 1), (21, 1), (22, 1)]),
        ),
        lines_xml=make_lines(*([(n, 1) for n in [13, 17, 18, 19, 20, 21, 22]])),
    ),
)


# ── TestPercent ─────────────────────────────────────────────────────────────────

class TestPercent:
    def test_rounds_to_two_decimals(self):
        assert ci.percent(0.9872) == 98.72

    def test_zero(self):
        assert ci.percent(0.0) == 0.0

    def test_one(self):
        assert ci.percent(1.0) == 100.0


# ── TestDelta ───────────────────────────────────────────────────────────────────

class TestDelta:
    def test_improvement(self):
        assert ci.delta(80.0, 85.0) == 5.0

    def test_regression(self):
        assert ci.delta(85.0, 80.0) == -5.0

    def test_no_change(self):
        assert ci.delta(80.0, 80.0) == 0.0


# ── TestFormatPct ───────────────────────────────────────────────────────────────

class TestFormatPct:
    def test_positive_has_plus_sign(self):
        assert ci.format_pct(1.23) == "+1.23%"

    def test_negative_no_plus_sign(self):
        assert ci.format_pct(-0.50) == "-0.50%"

    def test_zero_has_no_sign(self):
        assert ci.format_pct(0.0) == "0.00%"


# ── TestParseCobertura ──────────────────────────────────────────────────────────

class TestParseCobertura:
    def test_global_stats(self):
        xml = make_xml(line_rate="0.9872", lines_covered="738", lines_valid="748")
        data = ci.parse_cobertura(xml)
        assert data["global"]["line_rate"] == 0.9872
        assert data["global"]["lines_covered"] == 738
        assert data["global"]["lines_valid"] == 748

    def test_per_file_line_rate(self):
        data = ci.parse_cobertura(HANDLER_XML)
        f = data["files"]["HealthCheck/Application/Handler.php"]
        assert f["line_rate"] == 1.0
        assert f["lines_covered"] == 7
        assert f["lines_valid"] == 7

    def test_per_method_stats(self):
        data = ci.parse_cobertura(HANDLER_XML)
        methods = data["files"]["HealthCheck/Application/Handler.php"]["methods"]
        assert methods["__construct"]["line_rate"] == 1.0
        assert methods["__construct"]["lines_covered"] == 1
        assert methods["__construct"]["lines_valid"] == 1
        assert methods["__invoke"]["lines_valid"] == 6

    def test_first_line(self):
        data = ci.parse_cobertura(HANDLER_XML)
        methods = data["files"]["HealthCheck/Application/Handler.php"]["methods"]
        assert methods["__construct"]["first_line"] == 13
        assert methods["__invoke"]["first_line"] == 17

    def test_first_line_zero_for_method_with_no_lines(self):
        xml = make_xml(
            classes=make_class(
                "Abstract",
                "src/Abstract.php",
                methods_xml=make_methods(make_method("doSomething", [])),
                lines_xml=make_lines(),
            )
        )
        data = ci.parse_cobertura(xml)
        assert data["files"]["src/Abstract.php"]["methods"]["doSomething"]["first_line"] == 0

    def test_method_key_disambiguation_when_two_classes_share_name(self):
        xml = make_xml(
            classes=(
                make_class(
                    "ClassA",
                    "src/Foo.php",
                    methods_xml=make_methods(make_method("__construct", [(10, 1)])),
                    lines_xml=make_lines((10, 1)),
                )
                + make_class(
                    "ClassB",
                    "src/Foo.php",
                    methods_xml=make_methods(make_method("__construct", [(20, 1)])),
                    lines_xml=make_lines((20, 1)),
                )
            )
        )
        data = ci.parse_cobertura(xml)
        methods = data["files"]["src/Foo.php"]["methods"]
        assert "ClassA::__construct" in methods
        assert "ClassB::__construct" in methods
        assert "__construct" not in methods

    def test_unique_method_name_not_disambiguated(self):
        xml = make_xml(
            classes=make_class(
                "ClassA",
                "src/Foo.php",
                methods_xml=make_methods(make_method("uniqueMethod", [(10, 1)])),
                lines_xml=make_lines((10, 1)),
            )
        )
        data = ci.parse_cobertura(xml)
        assert "uniqueMethod" in data["files"]["src/Foo.php"]["methods"]

    def test_generated_at_includes_timezone(self):
        data = ci.parse_cobertura(HANDLER_XML)
        from datetime import datetime
        dt = datetime.fromisoformat(data["generated_at"])
        assert dt.tzinfo is not None

    def test_multiple_classes_same_file_aggregates_lines(self):
        xml = make_xml(
            classes=(
                make_class(
                    "ClassA",
                    "src/Foo.php",
                    lines_xml=make_lines((10, 1), (11, 0)),
                )
                + make_class(
                    "ClassB",
                    "src/Foo.php",
                    lines_xml=make_lines((20, 1), (21, 1)),
                )
            )
        )
        data = ci.parse_cobertura(xml)
        f = data["files"]["src/Foo.php"]
        assert f["lines_valid"] == 4
        assert f["lines_covered"] == 3


# ── TestCompareGlobal ───────────────────────────────────────────────────────────

class TestCompareGlobal:
    def _cov(self, rate):
        return {"global": {"line_rate": rate, "lines_covered": 0, "lines_valid": 0}, "files": {}}

    def test_improvement(self):
        result = ci.compare_global(self._cov(0.80), self._cov(0.85))
        assert result["baseline"] == 80.0
        assert result["pr"] == 85.0
        assert result["delta"] == 5.0

    def test_regression(self):
        result = ci.compare_global(self._cov(0.85), self._cov(0.80))
        assert result["delta"] == -5.0

    def test_equal(self):
        result = ci.compare_global(self._cov(0.85), self._cov(0.85))
        assert result["delta"] == 0.0


# ── TestCompareChangedFiles ─────────────────────────────────────────────────────

class TestCompareChangedFiles:
    def _cov(self, files):
        return {"global": {"line_rate": 1.0, "lines_covered": 10, "lines_valid": 10}, "files": files}

    def _file(self, line_rate, lines_valid=15):
        covered = round(line_rate * lines_valid)
        return {"line_rate": line_rate, "lines_covered": covered, "lines_valid": lines_valid, "methods": {}}

    def test_regression_included(self):
        baseline = self._cov({"src/Foo.php": self._file(0.9)})
        pr = self._cov({"src/Foo.php": self._file(0.8)})
        results = ci.compare_changed_files(baseline, pr, ["src/Foo.php"])
        assert len(results) == 1
        assert results[0]["delta"] < 0

    def test_new_file(self):
        baseline = self._cov({})
        pr = self._cov({"src/New.php": self._file(0.9)})
        results = ci.compare_changed_files(baseline, pr, ["src/New.php"])
        assert len(results) == 1
        assert results[0]["is_new"] is True
        assert results[0]["baseline"] is None

    def test_below_min_lines_excluded(self):
        baseline = self._cov({})
        pr = self._cov({"src/Tiny.php": self._file(1.0, lines_valid=5)})
        results = ci.compare_changed_files(baseline, pr, ["src/Tiny.php"])
        assert results == []

    def test_file_not_in_pr_excluded(self):
        baseline = self._cov({"src/Foo.php": self._file(0.9)})
        pr = self._cov({"src/Foo.php": self._file(0.8)})
        results = ci.compare_changed_files(baseline, pr, ["src/Other.php"])
        assert results == []


# ── TestCompareChangedMethods ───────────────────────────────────────────────────

class TestCompareChangedMethods:
    def _cov(self, files):
        return {"global": {"line_rate": 1.0, "lines_covered": 10, "lines_valid": 10}, "files": files}

    def _method(self, line_rate, lines_valid=5, first_line=10):
        covered = round(line_rate * lines_valid)
        return {"line_rate": line_rate, "lines_covered": covered, "lines_valid": lines_valid, "first_line": first_line}

    def _file(self, methods, lines_valid=20):
        return {"line_rate": 1.0, "lines_covered": lines_valid, "lines_valid": lines_valid, "methods": methods}

    def test_regression_included(self):
        baseline = self._cov({"src/Foo.php": self._file({"doFoo": self._method(0.9)})})
        pr = self._cov({"src/Foo.php": self._file({"doFoo": self._method(0.6)})})
        results = ci.compare_changed_methods(baseline, pr, ["src/Foo.php"])
        assert len(results) == 1
        assert results[0]["delta"] < 0

    def test_new_method(self):
        baseline = self._cov({"src/Foo.php": self._file({})})
        pr = self._cov({"src/Foo.php": self._file({"newMethod": self._method(0.8)})})
        results = ci.compare_changed_methods(baseline, pr, ["src/Foo.php"])
        assert len(results) == 1
        assert results[0]["is_new"] is True

    def test_file_not_in_pr_excluded(self):
        baseline = self._cov({})
        pr = self._cov({})
        results = ci.compare_changed_methods(baseline, pr, ["src/Foo.php"])
        assert results == []

    def test_below_min_method_lines_excluded(self):
        baseline = self._cov({})
        pr = self._cov({"src/Foo.php": self._file({"tiny": self._method(1.0, lines_valid=2)})})
        results = ci.compare_changed_methods(baseline, pr, ["src/Foo.php"])
        assert results == []

    def test_first_line_propagated(self):
        baseline = self._cov({})
        pr = self._cov({"src/Foo.php": self._file({"doSomething": self._method(0.8, first_line=42)})})
        results = ci.compare_changed_methods(baseline, pr, ["src/Foo.php"])
        assert results[0]["first_line"] == 42


# ── TestBuildGithubAnnotation ───────────────────────────────────────────────────

class TestBuildGithubAnnotation:
    def test_no_file(self):
        assert ci.build_github_annotation("message") == "::warning::message"

    def test_file_only(self):
        assert ci.build_github_annotation("msg", file="src/Foo.php") == "::warning file=src/Foo.php::msg"

    def test_file_and_line(self):
        assert ci.build_github_annotation("msg", file="src/Foo.php", line=42) == "::warning file=src/Foo.php,line=42::msg"


# ── TestCollectAnnotations ──────────────────────────────────────────────────────

class TestCollectAnnotations:
    def _global(self, baseline, pr):
        return {"baseline": baseline, "pr": pr, "delta": ci.delta(baseline, pr)}

    def _file(self, file, baseline, pr, is_new=False):
        return {
            "file": file,
            "baseline": baseline,
            "pr": pr,
            "delta": ci.delta(baseline, pr) if not is_new else None,
            "is_new": is_new,
            "lines_valid": 20,
        }

    def _method(self, file, method, baseline, pr, is_new=False, first_line=10):
        return {
            "file": file,
            "method": method,
            "baseline": baseline,
            "pr": pr,
            "delta": ci.delta(baseline, pr) if not is_new else None,
            "is_new": is_new,
            "first_line": first_line,
        }

    def test_no_regressions_returns_empty_list(self):
        result = ci.collect_annotations(self._global(90.0, 90.0), [self._file("src/Foo.php", 90.0, 90.0)], [])
        assert result == []

    def test_global_threshold_triggered(self):
        result = ci.collect_annotations(self._global(90.0, 89.0), [], [])
        assert len(result) == 1
        assert "Global coverage decreased" in result[0]
        assert "::warning::" in result[0]

    def test_global_threshold_not_triggered_within_limit(self):
        result = ci.collect_annotations(self._global(90.0, 89.6), [], [])
        assert result == []

    def test_file_threshold_triggered(self):
        result = ci.collect_annotations(
            self._global(90.0, 90.0),
            [self._file("src/Foo.php", 90.0, 87.0)],
            [],
        )
        assert len(result) == 1
        assert "::warning file=src/Foo.php::" in result[0]

    def test_file_threshold_not_triggered_within_limit(self):
        result = ci.collect_annotations(
            self._global(90.0, 90.0),
            [self._file("src/Foo.php", 90.0, 89.0)],
            [],
        )
        assert result == []

    def test_new_file_low_coverage_triggered(self):
        result = ci.collect_annotations(
            self._global(90.0, 90.0),
            [self._file("src/New.php", None, 70.0, is_new=True)],
            [],
        )
        assert len(result) == 1
        assert "::warning file=src/New.php::" in result[0]

    def test_new_file_ok_coverage_not_triggered(self):
        result = ci.collect_annotations(
            self._global(90.0, 90.0),
            [self._file("src/New.php", None, 85.0, is_new=True)],
            [],
        )
        assert result == []

    def test_method_threshold_triggered(self):
        result = ci.collect_annotations(
            self._global(90.0, 90.0),
            [],
            [self._method("src/Foo.php", "doFoo", 90.0, 80.0, first_line=10)],
        )
        assert len(result) == 1
        assert "::warning file=src/Foo.php,line=10::" in result[0]

    def test_method_threshold_not_triggered_within_limit(self):
        result = ci.collect_annotations(
            self._global(90.0, 90.0),
            [],
            [self._method("src/Foo.php", "doFoo", 90.0, 86.0)],
        )
        assert result == []

    def test_new_method_low_coverage_triggered(self):
        result = ci.collect_annotations(
            self._global(90.0, 90.0),
            [],
            [self._method("src/Foo.php", "newMethod", None, 60.0, is_new=True, first_line=5)],
        )
        assert len(result) == 1

    def test_new_method_ok_coverage_not_triggered(self):
        result = ci.collect_annotations(
            self._global(90.0, 90.0),
            [],
            [self._method("src/Foo.php", "newMethod", None, 75.0, is_new=True)],
        )
        assert result == []


# ── TestBuildSummary ────────────────────────────────────────────────────────────

class TestBuildSummary:
    def _global(self, baseline=90.0, pr=90.0):
        return {"baseline": baseline, "pr": pr, "delta": ci.delta(baseline, pr)}

    def _file(self, file, baseline=90.0, pr=90.0, is_new=False):
        return {
            "file": file,
            "baseline": baseline if not is_new else None,
            "pr": pr,
            "delta": ci.delta(baseline, pr) if not is_new else None,
            "is_new": is_new,
            "lines_valid": 20,
        }

    def _method(self, method, file, baseline=90.0, pr=90.0, is_new=False):
        return {
            "method": method,
            "file": file,
            "baseline": baseline if not is_new else None,
            "pr": pr,
            "delta": ci.delta(baseline, pr) if not is_new else None,
            "is_new": is_new,
            "first_line": 10,
        }

    def test_global_section_always_present(self):
        summary = ci.build_summary(self._global(), [], [])
        assert "## Global Coverage" in summary
        assert "90.00%" in summary

    def test_changed_files_section_omitted_when_empty(self):
        assert "## Changed Files" not in ci.build_summary(self._global(), [], [])

    def test_changed_files_section_present(self):
        summary = ci.build_summary(self._global(), [self._file("src/Foo.php")], [])
        assert "## Changed Files" in summary
        assert "src/Foo.php" in summary

    def test_method_section_omitted_when_empty(self):
        assert "## Method Coverage" not in ci.build_summary(self._global(), [], [])

    def test_method_section_present(self):
        summary = ci.build_summary(self._global(), [], [self._method("doFoo", "src/Foo.php")])
        assert "## Method Coverage" in summary

    def test_new_file_shows_new_in_baseline_column(self):
        summary = ci.build_summary(self._global(), [self._file("src/New.php", is_new=True)], [])
        assert "NEW" in summary

    def test_sorted_by_delta_ascending(self):
        files = [
            self._file("src/Better.php", baseline=90.0, pr=95.0),
            self._file("src/Worse.php", baseline=90.0, pr=85.0),
        ]
        summary = ci.build_summary(self._global(), files, [])
        assert summary.index("src/Worse.php") < summary.index("src/Better.php")

    def test_attention_needed_on_global_regression(self):
        summary = ci.build_summary(self._global(90.0, 85.0), [], [])
        assert "## Attention Needed" in summary

    def test_attention_needed_on_file_regression(self):
        summary = ci.build_summary(
            self._global(),
            [self._file("src/Foo.php", baseline=90.0, pr=85.0)],
            [],
        )
        assert "## Attention Needed" in summary

    def test_attention_needed_new_file_low_coverage(self):
        summary = ci.build_summary(
            self._global(),
            [self._file("src/New.php", pr=70.0, is_new=True)],
            [],
        )
        assert "## Attention Needed" in summary
        assert "src/New.php" in summary

    def test_attention_needed_new_method_low_coverage(self):
        summary = ci.build_summary(
            self._global(),
            [],
            [self._method("newMethod", "src/Foo.php", pr=60.0, is_new=True)],
        )
        assert "## Attention Needed" in summary
        assert "newMethod" in summary

    def test_attention_needed_method_regression(self):
        summary = ci.build_summary(
            self._global(),
            [],
            [self._method("doFoo", "src/Foo.php", baseline=90.0, pr=80.0)],
        )
        assert "## Attention Needed" in summary
        assert "doFoo" in summary

    def test_no_attention_section_when_no_regressions(self):
        summary = ci.build_summary(self._global(), [self._file("src/Foo.php")], [])
        assert "## Attention Needed" not in summary


# ── TestDefaultRunGit ───────────────────────────────────────────────────────────

class TestDefaultRunGit:
    def test_returns_stdout_from_subprocess(self):
        output = ci._default_run_git(["git", "version"])
        assert "git version" in output


# ── TestGetChangedFiles ─────────────────────────────────────────────────────────

class TestGetChangedFiles:
    def test_filters_php_files(self):
        def run_git(_cmd):
            return "src/Foo.php\nsrc/Bar.ts\ndocs/README.md\n"
        assert ci.get_changed_files("main", run_git=run_git) == ["src/Foo.php"]

    def test_dedup_and_sort(self):
        def run_git(_cmd):
            return "src/Foo.php\nsrc/Bar.php\nsrc/Foo.php\n"
        assert ci.get_changed_files("main", run_git=run_git) == ["src/Bar.php", "src/Foo.php"]

    def test_empty_output(self):
        assert ci.get_changed_files("main", run_git=lambda _: "") == []

    def test_passes_base_ref_in_command(self):
        captured = {}
        def run_git(cmd):
            captured["cmd"] = cmd
            return ""
        ci.get_changed_files("feature-branch", run_git=run_git)
        assert any("origin/feature-branch...HEAD" in arg for arg in captured["cmd"])

    def test_uses_default_run_git_when_not_provided(self, monkeypatch):
        monkeypatch.setattr(ci, "_default_run_git", lambda _cmd: "src/Bar.php\n")
        result = ci.get_changed_files("main")
        assert result == ["src/Bar.php"]


# ── TestWriteGithubOutput ───────────────────────────────────────────────────────

class TestWriteGithubOutput:
    def test_no_op_when_env_key_absent(self):
        opened = []
        ci.write_github_output("key", "val", {}, lambda p, *a, **k: opened.append(p) or io.StringIO())
        assert opened == []

    def test_appends_key_value(self, tmp_path):
        out_file = tmp_path / "github_output"
        out_file.write_text("")
        ci.write_github_output("KEY", "value", {"GITHUB_OUTPUT": str(out_file)}, open)
        assert out_file.read_text() == "KEY=value\n"

    def test_appends_to_existing_content(self, tmp_path):
        out_file = tmp_path / "github_output"
        out_file.write_text("EXISTING=old\n")
        ci.write_github_output("NEW", "val", {"GITHUB_OUTPUT": str(out_file)}, open)
        assert "EXISTING=old\n" in out_file.read_text()
        assert "NEW=val\n" in out_file.read_text()


# ── TestWriteStepSummary ────────────────────────────────────────────────────────

class TestWriteStepSummary:
    def test_no_op_when_env_key_absent(self):
        opened = []
        ci.write_step_summary("content", {}, lambda p, *a, **k: opened.append(p) or io.StringIO())
        assert opened == []

    def test_appends_content(self, tmp_path):
        summary_file = tmp_path / "summary.md"
        summary_file.write_text("existing\n")
        ci.write_step_summary("new content", {"GITHUB_STEP_SUMMARY": str(summary_file)}, open)
        assert "existing\n" in summary_file.read_text()
        assert "new content" in summary_file.read_text()


# ── TestEmitAnnotations ─────────────────────────────────────────────────────────

class TestEmitAnnotations:
    def test_each_annotation_printed_once(self):
        printed = []
        ci.emit_annotations(["ann1", "ann2"], print_fn=printed.append)
        assert printed == ["ann1", "ann2"]

    def test_empty_list_no_calls(self):
        printed = []
        ci.emit_annotations([], print_fn=printed.append)
        assert printed == []


# ── TestCmdParse ────────────────────────────────────────────────────────────────

class TestCmdParse:
    def test_writes_valid_json_returns_0(self, tmp_path):
        output = tmp_path / "out.json"
        result = ci.cmd_parse(
            "cobertura.xml",
            str(output),
            read_fn=lambda _p: HANDLER_XML,
            write_fn=lambda _p, c: output.write_text(c),
        )
        assert result == 0
        data = json.loads(output.read_text())
        assert "global" in data
        assert "files" in data
        assert "generated_at" in data

    def test_returns_1_on_missing_file(self):
        def raise_not_found(_p):
            raise FileNotFoundError("missing.xml")
        result = ci.cmd_parse("missing.xml", "out.json", read_fn=raise_not_found, write_fn=lambda _p, _c: None)
        assert result == 1

    def test_returns_1_on_invalid_xml(self, capsys):
        result = ci.cmd_parse(
            "bad.xml",
            "out.json",
            read_fn=lambda _p: "<unclosed",
            write_fn=lambda _p, _c: None,
        )
        assert result == 1
        assert "invalid XML" in capsys.readouterr().err

    def test_missing_file_prints_to_stderr(self, capsys):
        def raise_not_found(_p):
            raise FileNotFoundError("missing.xml")
        ci.cmd_parse("missing.xml", "out.json", read_fn=raise_not_found, write_fn=lambda _p, _c: None)
        assert "missing.xml" in capsys.readouterr().err


# ── TestCmdCompare ──────────────────────────────────────────────────────────────

class TestCmdCompare:
    def _cov(self, line_rate=1.0, files=None):
        return {
            "global": {"line_rate": line_rate, "lines_covered": 100, "lines_valid": 100},
            "files": files or {},
        }

    def _write(self, path, data):
        path.write_text(json.dumps(data))
        return str(path)

    def test_returns_0_always(self, tmp_path):
        baseline = self._write(tmp_path / "baseline.json", self._cov())
        pr = self._write(tmp_path / "pr.json", self._cov())
        result = ci.cmd_compare(baseline, pr, "main", None, {}, lambda _: "", print, open)
        assert result == 0

    def test_writes_summary_file(self, tmp_path):
        baseline = self._write(tmp_path / "baseline.json", self._cov())
        pr = self._write(tmp_path / "pr.json", self._cov())
        summary_path = str(tmp_path / "report.md")
        ci.cmd_compare(baseline, pr, "main", summary_path, {}, lambda _: "", print, open)
        content = open(summary_path).read()
        assert "Coverage Report" in content

    def test_calls_write_github_output_twice(self, tmp_path):
        baseline = self._write(tmp_path / "baseline.json", self._cov())
        pr = self._write(tmp_path / "pr.json", self._cov())
        out_file = tmp_path / "github_output"
        out_file.write_text("")
        ci.cmd_compare(
            baseline, pr, "main", None,
            {"GITHUB_OUTPUT": str(out_file)},
            lambda _: "", print, open,
        )
        content = out_file.read_text()
        assert "global_coverage_delta=" in content
        assert "changed_files_regressions=" in content

    def test_calls_write_step_summary(self, tmp_path):
        baseline = self._write(tmp_path / "baseline.json", self._cov())
        pr = self._write(tmp_path / "pr.json", self._cov())
        summary_file = tmp_path / "step_summary"
        summary_file.write_text("")
        ci.cmd_compare(
            baseline, pr, "main", None,
            {"GITHUB_STEP_SUMMARY": str(summary_file)},
            lambda _: "", print, open,
        )
        assert "Coverage Report" in summary_file.read_text()

    def test_emits_annotations_on_regression(self, tmp_path):
        file_entry_ok = {"line_rate": 0.95, "lines_covered": 19, "lines_valid": 20, "methods": {}}
        file_entry_bad = {"line_rate": 0.70, "lines_covered": 14, "lines_valid": 20, "methods": {}}
        baseline_data = {
            "global": {"line_rate": 0.95, "lines_covered": 95, "lines_valid": 100},
            "files": {"src/Foo.php": file_entry_ok},
        }
        pr_data = {
            "global": {"line_rate": 0.85, "lines_covered": 85, "lines_valid": 100},
            "files": {"src/Foo.php": file_entry_bad},
        }
        baseline = self._write(tmp_path / "baseline.json", baseline_data)
        pr = self._write(tmp_path / "pr.json", pr_data)
        printed = []
        ci.cmd_compare(
            baseline, pr, "main", None, {},
            lambda _: "src/Foo.php\n",
            print_fn=printed.append,
            open_fn=open,
        )
        assert any("::warning" in ann for ann in printed)

    def test_passes_base_ref_to_run_git(self, tmp_path):
        baseline = self._write(tmp_path / "baseline.json", self._cov())
        pr = self._write(tmp_path / "pr.json", self._cov())
        captured = {}
        def run_git(cmd):
            captured["cmd"] = cmd
            return ""
        ci.cmd_compare(baseline, pr, "feature-branch", None, {}, run_git, print, open)
        assert any("origin/feature-branch...HEAD" in arg for arg in captured["cmd"])


# ── TestParseArgs ───────────────────────────────────────────────────────────────

class TestParseArgs:
    def test_parse_subcommand_defaults(self):
        args = ci._build_parser().parse_args(["parse"])
        assert args.subcommand == "parse"
        assert args.cobertura == "var/coverage/php/cobertura.xml"
        assert args.output == "var/coverage/php/coverage.json"

    def test_parse_subcommand_custom_paths(self):
        args = ci._build_parser().parse_args(["parse", "--cobertura", "a.xml", "--output", "b.json"])
        assert args.cobertura == "a.xml"
        assert args.output == "b.json"

    def test_compare_subcommand_required_args(self):
        args = ci._build_parser().parse_args([
            "compare", "--baseline", "b.json", "--pr", "p.json", "--base-ref", "main",
        ])
        assert args.subcommand == "compare"
        assert args.baseline == "b.json"
        assert args.pr == "p.json"
        assert args.base_ref == "main"

    def test_compare_summary_file_defaults_to_none(self):
        args = ci._build_parser().parse_args([
            "compare", "--baseline", "b.json", "--pr", "p.json", "--base-ref", "main",
        ])
        assert args.summary_file is None

    def test_compare_summary_file_set(self):
        args = ci._build_parser().parse_args([
            "compare", "--baseline", "b.json", "--pr", "p.json", "--base-ref", "main",
            "--summary-file", "report.md",
        ])
        assert args.summary_file == "report.md"

    def test_unknown_subcommand_exits(self):
        with pytest.raises(SystemExit):
            ci._build_parser().parse_args(["unknown"])


# ── TestMain ────────────────────────────────────────────────────────────────────

class TestMain:
    def test_no_subcommand_returns_1(self, capsys):
        assert ci.main([]) == 1

    def test_dispatches_to_parse(self, tmp_path):
        cobertura = tmp_path / "cobertura.xml"
        cobertura.write_text(HANDLER_XML)
        out = tmp_path / "out.json"
        result = ci.main(["parse", "--cobertura", str(cobertura), "--output", str(out)])
        assert result == 0
        data = json.loads(out.read_text())
        assert "global" in data

    def test_dispatches_to_compare(self, tmp_path):
        def make_cov():
            return {"global": {"line_rate": 1.0, "lines_covered": 100, "lines_valid": 100}, "files": {}}
        baseline = tmp_path / "baseline.json"
        pr = tmp_path / "pr.json"
        baseline.write_text(json.dumps(make_cov()))
        pr.write_text(json.dumps(make_cov()))
        result = ci.main([
            "compare",
            "--baseline", str(baseline),
            "--pr", str(pr),
            "--base-ref", "main",
        ], run_git=lambda _: "")
        assert result == 0

    def test_open_fn_threaded_through_parse(self, tmp_path):
        cobertura = tmp_path / "cobertura.xml"
        cobertura.write_text(HANDLER_XML)
        out = tmp_path / "out.json"
        opened = []
        real_open = open
        def tracking_open(path, *args, **kwargs):
            opened.append(str(path))
            return real_open(path, *args, **kwargs)
        ci.main(["parse", "--cobertura", str(cobertura), "--output", str(out)], open_fn=tracking_open)
        assert str(cobertura) in opened
        assert str(out) in opened

    def test_run_git_threaded_through_compare(self, tmp_path):
        def make_cov():
            return {"global": {"line_rate": 1.0, "lines_covered": 100, "lines_valid": 100}, "files": {}}
        baseline = tmp_path / "baseline.json"
        pr = tmp_path / "pr.json"
        baseline.write_text(json.dumps(make_cov()))
        pr.write_text(json.dumps(make_cov()))
        calls = []
        def tracking_git(cmd):
            calls.append(cmd)
            return ""
        ci.main([
            "compare",
            "--baseline", str(baseline),
            "--pr", str(pr),
            "--base-ref", "main",
        ], run_git=tracking_git)
        assert any("origin/main...HEAD" in arg for cmd in calls for arg in cmd)
