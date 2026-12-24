---
name: score-jumpersedge
description: Score JumpersEdge against its use cases and score each Swift file against the code standard. Use when asked how ready the app is, or to check a pull request or file.
---

# Score JumpersEdge

Two scores: how much of the app's job it does (`use-cases.md`), and how good
each Swift file is (`code-standards.md`). Report findings; do not change app code.

## Pick the scope
- **Full:** every use case and every Swift file.
- **Changed files** (a pull request): the Swift files in
  `git diff --name-only origin/main...HEAD`, plus every use case those files touch.

## Review
1. Note the commit being scored (`git rev-parse --short HEAD`).
2. For a full run, review in parallel with subagents if the user allows it:
   one for the use cases, and one per group of related files. Each reads
   `code-standards.md` or `use-cases.md` and returns JSON in the shape below.
3. A use case passes only on evidence from running it: a test that was run, or
   behavior seen on a simulator or device. Reading code is never enough.
4. Check every high or medium finding against the code yourself before keeping it.

## Results file
```json
{
  "commit": "abc1234",
  "use_cases": [{"id": "UC1", "status": "unproven", "note": "why"}],
  "files": [{"path": "JumpersEdge/AppColors.swift",
             "findings": [{"severity": "low", "line": 12, "summary": "what and why"}]}]
}
```
Status is one of `pass`, `unproven`, `partial`, `missing`, `fail`.

On a pull request this runs by itself (`.github/workflows/scorecard.yml`),
which needs the `CLAUDE_CODE_OAUTH_TOKEN` repository secret.

## Score
    python3 .claude/skills/score-jumpersedge/score.py results.json
Add `--changed` for a pull request run. The script refuses a full run that skips
a use case or a file. Give the user both headline numbers, the gaps, and the
files below 80.
