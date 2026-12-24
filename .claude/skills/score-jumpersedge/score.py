#!/usr/bin/env python3
"""Turn a review results file into the JumpersEdge scorecard."""
import json
import re
import subprocess
import sys
from pathlib import Path

POINTS = {"high": 15, "medium": 7, "low": 2}
STATUSES = ("pass", "unproven", "partial", "missing", "fail")
PASS_MARK = 80


def mechanical(path):
    """Findings a script can spot reliably. Test files may force unwrap."""
    lines = Path(path).read_text().splitlines()
    found = []
    for number, line in enumerate(lines, 1):
        code = line.split("//")[0]
        # `!` right after a name or bracket, but not `!=` or an IBOutlet type.
        unwrap = re.search(r"try!|[\w)\]]!(?!=)", re.sub(r'"[^"]*"', '""', code))
        declared_type = re.search(r":\s*[\w.]+!", code)
        if unwrap and not declared_type and "Tests" not in path:
            found.append({"severity": "low", "line": number, "summary": "force unwrap"})
        if re.search(r"(?<![\w.])print\(", code):
            found.append({"severity": "low", "line": number, "summary": "print call"})
    if len(lines) > 400:
        found.append({"severity": "low", "line": len(lines), "summary": "file over 400 lines"})
    return found


def main():
    args = [a for a in sys.argv[1:] if a != "--changed"]
    changed_only = "--changed" in sys.argv
    if len(args) != 1:
        sys.exit("usage: score.py results.json [--changed]")
    results = json.loads(Path(args[0]).read_text())

    here = Path(__file__).parent
    cases = dict(re.findall(r"^\| (UC\d+) \| (.*?) \|", (here / "use-cases.md").read_text(), re.M))
    reviewed = {c["id"]: c for c in results.get("use_cases", [])}
    files = {f["path"]: f.get("findings", []) for f in results.get("files", [])}

    bad = [i for i, c in reviewed.items() if i not in cases or c["status"] not in STATUSES]
    if bad:
        sys.exit(f"unknown use case or status: {', '.join(bad)}")

    if not changed_only:
        tracked = subprocess.run(["git", "ls-files", "*.swift"], capture_output=True,
                                 text=True, check=True).stdout.split()
        skipped = [i for i in cases if i not in reviewed] + [p for p in tracked if p not in files]
        if skipped:
            sys.exit(f"not reviewed: {', '.join(skipped)}")

    print(f"# JumpersEdge scorecard ({results.get('commit', 'unknown commit')})")
    if reviewed:
        total = len(reviewed)
        count = {s: sum(c["status"] == s for c in reviewed.values()) for s in STATUSES}
        built = count["pass"] + count["unproven"]
        print(f"\n## Use cases\nProven: {count['pass']}/{total}. Built: {built}/{total}.\n")
        print("| ID | Use case | Status | Note |\n|---|---|---|---|")
        for i in cases:
            if i in reviewed:
                note = reviewed[i].get("note", "").replace("|", "/")
                print(f"| {i} | {cases[i]} | {reviewed[i]['status']} | {note} |")

    scores = {}
    for path, findings in files.items():
        every = findings + mechanical(path)
        scores[path] = (max(0, 100 - sum(POINTS[f["severity"]] for f in every)), every)
    if scores:
        average = sum(s for s, _ in scores.values()) / len(scores)
        passing = sum(s >= PASS_MARK for s, _ in scores.values())
        print(f"\n## Code\nAverage {average:.0f}/100. {passing}/{len(scores)} files pass ({PASS_MARK}+).\n")
        print("| File | Score | High | Medium | Low |\n|---|---|---|---|---|")
        ordered = sorted(scores.items(), key=lambda item: item[1][0])
        for path, (score, found) in ordered:
            n = [sum(f["severity"] == s for f in found) for s in POINTS]
            print(f"| {path} | {score} | {n[0]} | {n[1]} | {n[2]} |")
        print("\n## Findings")
        for path, (_, found) in ordered:
            for f in sorted(found, key=lambda f: -POINTS[f["severity"]]):
                print(f"- **{f['severity']}** {path}:{f.get('line', '?')} {f['summary']}")


if __name__ == "__main__":
    main()
