#!/usr/bin/env python3

import argparse
import json
import os
import subprocess
import sys
import xml.etree.ElementTree as ET
from datetime import datetime, timezone

WARNING_GLOBAL_THRESHOLD = -0.5
WARNING_FILE_THRESHOLD = -2.0
WARNING_METHOD_THRESHOLD = -5.0
NEW_FILE_MIN_COVERAGE = 80.0
NEW_METHOD_MIN_COVERAGE = 70.0
MIN_EXECUTABLE_LINES = 10
MIN_METHOD_LINES = 3


# ── Pure helpers ────────────────────────────────────────────────────────────────

def percent(rate: float) -> float:
    return round(rate * 100, 2)


def delta(old: float, new: float) -> float:
    return round(new - old, 2)


def format_pct(value: float) -> str:
    sign = "+" if value > 0 else ""
    return f"{sign}{value:.2f}%"


def parse_cobertura(xml_text: str) -> dict:
    root = ET.fromstring(xml_text)

    result = {
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "global": {
            "line_rate": float(root.attrib.get("line-rate", 0)),
            "lines_covered": int(root.attrib.get("lines-covered", 0)),
            "lines_valid": int(root.attrib.get("lines-valid", 0)),
        },
        "files": {},
    }

    by_file: dict[str, list] = {}
    for class_node in root.findall(".//class"):
        filename = class_node.attrib["filename"]
        by_file.setdefault(filename, []).append(class_node)

    for filename, class_nodes in by_file.items():
        raw_methods: list[tuple[str, str, dict]] = []
        method_name_count: dict[str, int] = {}

        for class_node in class_nodes:
            class_name = class_node.attrib.get("name", "")
            for method_node in class_node.findall("./methods/method"):
                method_name = method_node.attrib["name"]
                lines = method_node.findall("./lines/line")
                valid = len(lines)
                covered = sum(1 for ln in lines if int(ln.attrib.get("hits", 0)) > 0)
                first_line = min((int(ln.attrib["number"]) for ln in lines), default=0)
                line_rate = covered / valid if valid else 0.0
                raw_methods.append((class_name, method_name, {
                    "line_rate": round(line_rate, 4),
                    "lines_covered": covered,
                    "lines_valid": valid,
                    "first_line": first_line,
                }))
                method_name_count[method_name] = method_name_count.get(method_name, 0) + 1

        methods: dict[str, dict] = {}
        for class_name, method_name, stats in raw_methods:
            key = f"{class_name}::{method_name}" if method_name_count[method_name] > 1 else method_name
            methods[key] = stats

        line_hits: dict[int, int] = {}
        for class_node in class_nodes:
            for line in class_node.findall("./lines/line"):
                number = int(line.attrib["number"])
                hits = int(line.attrib.get("hits", 0))
                line_hits[number] = max(line_hits.get(number, 0), hits)

        valid = len(line_hits)
        covered = sum(1 for h in line_hits.values() if h > 0)
        line_rate = covered / valid if valid else 0.0

        result["files"][filename] = {
            "line_rate": round(line_rate, 4),
            "lines_covered": covered,
            "lines_valid": valid,
            "methods": methods,
        }

    return result


def compare_global(baseline: dict, pr: dict) -> dict:
    baseline_rate = percent(baseline["global"]["line_rate"])
    pr_rate = percent(pr["global"]["line_rate"])
    return {
        "baseline": baseline_rate,
        "pr": pr_rate,
        "delta": delta(baseline_rate, pr_rate),
    }


def compare_changed_files(baseline: dict, pr: dict, changed_files: list) -> list:
    results = []
    baseline_files = baseline.get("files", {})
    pr_files = pr.get("files", {})

    for filename in changed_files:
        pr_data = pr_files.get(filename)
        if not pr_data:
            continue
        if pr_data["lines_valid"] < MIN_EXECUTABLE_LINES:
            continue

        pr_rate = percent(pr_data["line_rate"])
        baseline_data = baseline_files.get(filename)

        if baseline_data:
            baseline_rate = percent(baseline_data["line_rate"])
            file_delta = delta(baseline_rate, pr_rate)
            is_new = False
        else:
            baseline_rate = None
            file_delta = None
            is_new = True

        results.append({
            "file": filename,
            "baseline": baseline_rate,
            "pr": pr_rate,
            "delta": file_delta,
            "is_new": is_new,
            "lines_valid": pr_data["lines_valid"],
        })

    return results


def compare_changed_methods(baseline: dict, pr: dict, changed_files: list) -> list:
    results = []
    baseline_files = baseline.get("files", {})
    pr_files = pr.get("files", {})

    for filename in changed_files:
        pr_file = pr_files.get(filename)
        if not pr_file:
            continue

        baseline_file = baseline_files.get(filename) or {}
        pr_methods = pr_file.get("methods", {})
        baseline_methods = baseline_file.get("methods", {})

        for method_name, pr_method in pr_methods.items():
            if pr_method["lines_valid"] < MIN_METHOD_LINES:
                continue

            pr_rate = percent(pr_method["line_rate"])
            first_line = pr_method.get("first_line", 0)
            baseline_method = baseline_methods.get(method_name)

            if baseline_method:
                baseline_rate = percent(baseline_method["line_rate"])
                method_delta = delta(baseline_rate, pr_rate)
                is_new = False
            else:
                baseline_rate = None
                method_delta = None
                is_new = True

            results.append({
                "file": filename,
                "method": method_name,
                "baseline": baseline_rate,
                "pr": pr_rate,
                "delta": method_delta,
                "is_new": is_new,
                "first_line": first_line,
            })

    return results


def build_github_annotation(message: str, file: str | None = None, line: int | None = None) -> str:
    if file and line:
        return f"::warning file={file},line={line}::{message}"
    if file:
        return f"::warning file={file}::{message}"
    return f"::warning::{message}"


def collect_annotations(global_result: dict, file_results: list, method_results: list) -> list:
    annotations = []

    if global_result["delta"] < WARNING_GLOBAL_THRESHOLD:
        annotations.append(build_github_annotation(
            f"Global coverage decreased from {global_result['baseline']:.2f}% "
            f"to {global_result['pr']:.2f}% ({format_pct(global_result['delta'])})"
        ))

    for result in file_results:
        if result["is_new"]:
            if result["pr"] < NEW_FILE_MIN_COVERAGE:
                annotations.append(build_github_annotation(
                    f"New file coverage is {result['pr']:.2f}% "
                    f"(recommended minimum: {NEW_FILE_MIN_COVERAGE:.0f}%)",
                    file=result["file"],
                ))
        elif result["delta"] is not None and result["delta"] < WARNING_FILE_THRESHOLD:
            annotations.append(build_github_annotation(
                f"Coverage decreased from {result['baseline']:.2f}% "
                f"to {result['pr']:.2f}% ({format_pct(result['delta'])})",
                file=result["file"],
            ))

    for result in method_results:
        first_line = result["first_line"] or None
        if result["is_new"]:
            if result["pr"] < NEW_METHOD_MIN_COVERAGE:
                annotations.append(build_github_annotation(
                    f"New method coverage is {result['pr']:.2f}% "
                    f"(recommended minimum: {NEW_METHOD_MIN_COVERAGE:.0f}%)",
                    file=result["file"],
                    line=first_line,
                ))
        elif result["delta"] is not None and result["delta"] < WARNING_METHOD_THRESHOLD:
            annotations.append(build_github_annotation(
                f"Method {result['method']!r} coverage decreased from {result['baseline']:.2f}% "
                f"to {result['pr']:.2f}% ({format_pct(result['delta'])})",
                file=result["file"],
                line=first_line,
            ))

    return annotations


def build_summary(global_result: dict, file_results: list, method_results: list) -> str:
    lines = []

    lines.append("# Coverage Report")
    lines.append("")
    lines.append("## Global Coverage")
    lines.append("")
    lines.append("| Metric | Baseline | PR | Delta |")
    lines.append("|---|---|---|---|")
    lines.append(
        f"| Line Coverage | {global_result['baseline']:.2f}% | "
        f"{global_result['pr']:.2f}% | {format_pct(global_result['delta'])} |"
    )
    lines.append("")

    if file_results:
        lines.append("## Changed Files")
        lines.append("")
        lines.append("| File | Baseline | PR | Delta |")
        lines.append("|---|---|---|---|")

        for result in sorted(
            file_results,
            key=lambda r: r["delta"] if r["delta"] is not None else -999,
        ):
            baseline_col = f"{result['baseline']:.2f}%" if result["baseline"] is not None else "NEW"
            delta_col = format_pct(result["delta"]) if result["delta"] is not None else "-"
            lines.append(f"| `{result['file']}` | {baseline_col} | {result['pr']:.2f}% | {delta_col} |")

        lines.append("")

    if method_results:
        lines.append("## Method Coverage")
        lines.append("")
        lines.append("| Method | File | Baseline | PR | Delta |")
        lines.append("|---|---|---|---|---|")

        for result in sorted(
            method_results,
            key=lambda r: r["delta"] if r["delta"] is not None else -999,
        ):
            baseline_col = f"{result['baseline']:.2f}%" if result["baseline"] is not None else "NEW"
            delta_col = format_pct(result["delta"]) if result["delta"] is not None else "-"
            lines.append(
                f"| `{result['method']}` | `{result['file']}` | "
                f"{baseline_col} | {result['pr']:.2f}% | {delta_col} |"
            )

        lines.append("")

    attention = []

    if global_result["delta"] < WARNING_GLOBAL_THRESHOLD:
        attention.append(f"- Global coverage dropped by {format_pct(global_result['delta'])}")

    for result in file_results:
        if result["is_new"] and result["pr"] < NEW_FILE_MIN_COVERAGE:
            attention.append(f"- New file `{result['file']}` has low coverage ({result['pr']:.2f}%)")
        elif not result["is_new"] and result["delta"] is not None and result["delta"] < WARNING_FILE_THRESHOLD:
            attention.append(f"- `{result['file']}` coverage dropped by {format_pct(result['delta'])}")

    for result in method_results:
        if result["is_new"] and result["pr"] < NEW_METHOD_MIN_COVERAGE:
            attention.append(
                f"- New method `{result['method']}` in `{result['file']}` "
                f"has low coverage ({result['pr']:.2f}%)"
            )
        elif not result["is_new"] and result["delta"] is not None and result["delta"] < WARNING_METHOD_THRESHOLD:
            attention.append(
                f"- Method `{result['method']}` in `{result['file']}` "
                f"coverage dropped by {format_pct(result['delta'])}"
            )

    if attention:
        lines.append("## Attention Needed")
        lines.append("")
        lines.extend(attention)
        lines.append("")

    return "\n".join(lines)


# ── Side-effectful functions ────────────────────────────────────────────────────

def _default_run_git(cmd: list) -> str:
    return subprocess.run(cmd, capture_output=True, text=True, check=True).stdout


def get_changed_files(base_ref: str, run_git=None) -> list:
    if run_git is None:
        run_git = _default_run_git
    output = run_git(["git", "diff", "--name-only", f"origin/{base_ref}...HEAD"])
    files = [ln.strip() for ln in output.splitlines() if ln.strip().endswith(".php")]
    return sorted(set(files))


def write_github_output(key: str, value: str, environ: dict, open_fn) -> None:
    path = environ.get("GITHUB_OUTPUT")
    if not path:
        return
    with open_fn(path, "a", encoding="utf-8") as fh:
        fh.write(f"{key}={value}\n")


def write_step_summary(content: str, environ: dict, open_fn) -> None:
    path = environ.get("GITHUB_STEP_SUMMARY")
    if not path:
        return
    with open_fn(path, "a", encoding="utf-8") as fh:
        fh.write(content)


def emit_annotations(annotations: list, print_fn) -> None:
    for annotation in annotations:
        print_fn(annotation)


# ── Subcommand entry points ─────────────────────────────────────────────────────

def cmd_parse(cobertura_path: str, output_path: str, read_fn, write_fn) -> int:
    try:
        xml_text = read_fn(cobertura_path)
    except FileNotFoundError:
        print(f"Error: file not found: {cobertura_path}", file=sys.stderr)
        return 1

    try:
        data = parse_cobertura(xml_text)
    except ET.ParseError as e:
        print(f"Error: invalid XML: {e}", file=sys.stderr)
        return 1

    write_fn(output_path, json.dumps(data, indent=2))
    return 0


def cmd_compare(
    baseline_path: str,
    pr_path: str,
    base_ref: str,
    summary_path: str | None,
    environ: dict,
    run_git,
    print_fn,
    open_fn,
) -> int:
    with open_fn(baseline_path, "r", encoding="utf-8") as fh:
        baseline = json.load(fh)
    with open_fn(pr_path, "r", encoding="utf-8") as fh:
        pr = json.load(fh)

    changed_files = get_changed_files(base_ref, run_git=run_git)

    global_result = compare_global(baseline, pr)
    file_results = compare_changed_files(baseline, pr, changed_files)
    method_results = compare_changed_methods(baseline, pr, changed_files)

    annotations = collect_annotations(global_result, file_results, method_results)
    emit_annotations(annotations, print_fn)

    summary = build_summary(global_result, file_results, method_results)

    if summary_path:
        with open_fn(summary_path, "w", encoding="utf-8") as fh:
            fh.write(summary)

    write_step_summary(summary, environ, open_fn)
    write_github_output("global_coverage_delta", str(global_result["delta"]), environ, open_fn)

    negative = sum(1 for r in file_results if r["delta"] is not None and r["delta"] < 0)
    write_github_output("changed_files_regressions", str(negative), environ, open_fn)

    return 0


# ── Argument parsing ────────────────────────────────────────────────────────────

def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="coverage_ci.py")
    sub = parser.add_subparsers(dest="subcommand")

    parse_cmd = sub.add_parser("parse")
    parse_cmd.add_argument("--cobertura", default="var/coverage/php/cobertura.xml")
    parse_cmd.add_argument("--output", default="var/coverage/php/coverage.json")

    compare_cmd = sub.add_parser("compare")
    compare_cmd.add_argument("--baseline", required=True)
    compare_cmd.add_argument("--pr", required=True)
    compare_cmd.add_argument("--base-ref", required=True)
    compare_cmd.add_argument("--summary-file", default=None)

    return parser


def main(argv=None, environ=None, run_git=None, print_fn=print, open_fn=open) -> int:
    if environ is None:
        environ = os.environ
    if run_git is None:
        run_git = _default_run_git

    parser = _build_parser()
    args = parser.parse_args(argv)

    if args.subcommand is None:
        parser.print_help(sys.stderr)
        return 1

    if args.subcommand == "parse":
        def read_fn(path):
            with open_fn(path, "r", encoding="utf-8") as fh:
                return fh.read()

        def write_fn(path, content):
            with open_fn(path, "w", encoding="utf-8") as fh:
                fh.write(content)

        return cmd_parse(args.cobertura, args.output, read_fn, write_fn)

    return cmd_compare(
        args.baseline,
        args.pr,
        args.base_ref,
        args.summary_file,
        environ,
        run_git,
        print_fn,
        open_fn,
    )


if __name__ == "__main__":
    sys.exit(main())
