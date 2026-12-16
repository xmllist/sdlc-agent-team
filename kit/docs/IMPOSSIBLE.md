# Agent failure modes (IMPOSSIBLE.md)

Things agents could not do reliably on this project. Re-test each row when a new builder or reviewer
model is adopted; close the row with the model and date when it passes, keep it otherwise.

| ID | Failure mode | Seen in | Model(s) | Guard in place | Re-test recipe | Last tested |
|---|---|---|---|---|---|---|
| IM-1 | Copies a 40-char hash with one character missing | <task> r4–r5 | <reviewer model> | Script fills hashes; schema const | Ask for a blob id in a verdict | <date> |
| IM-2 | Patches one edge case per round instead of stating the invariant | <task> R5–R11 | <builder model> | Non-convergence rule | Give a carry/snapshot task, count rounds | <date> |
