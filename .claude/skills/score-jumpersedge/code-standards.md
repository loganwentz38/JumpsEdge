# Code standard (per Swift file)

Each file starts at 100. Every finding takes points off: high 15, medium 7,
low 2. The floor is 0 and a file passes at 80 or more.

- **high:** wrong results, data loss, a crash, or a frozen UI in normal use.
- **medium:** a bug in an edge case, a swallowed error the user needs to know
  about, logic that has no test, or a structure that makes bugs likely.
- **low:** dead code, duplication, magic numbers, misleading names or comments,
  missing accessibility labels.

Check, in this order: correctness, data safety, error handling, threading,
tests (for logic), structure and readability, UI conventions (shared colors
and styles, accessibility, Dynamic Type).

Report each defect once, in the file where it would be fixed. A finding needs a
line number and a concrete consequence; style preference alone is not a finding.
The script also takes 2 points off for each of: a force unwrap or `try!`, a
`print(` call, and a file over 400 lines.
