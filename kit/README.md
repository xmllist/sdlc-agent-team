# Review kit

Stack-agnostic scripts for the agent-team SDLC: preflight, model-free proof, anti-tampering check,
pinned independent reviewers, gate and a one-command pipeline. Bash + git + jq + node (no npm deps).

```
.review/
  config.env          project settings (commands, task id regex, reviewer pins, round cap)
  lib.sh              shared helpers
  preflight.sh        read-only checks before spending a run
  run-proof.sh        related proof on a committed HEAD; JUnit into $REPORT_DIR
  proof-check.mjs     deleted/disabled tests, runner config, failed/skipped, AC tests proven
  review.sh           codex | claude reviewer, pinned, JSON verdict, script fills head/base/reviewer
  gate.sh             P0/P1, AC coverage, owner waivers, required reviewers, round cap
  pipeline.sh         archive → preflight → proof → reviewers → gate → commit records
  review-prompt.md    reviewer prompt ({{TASK}}, {{AC}}); edit the project sentence and severities
  verdict.schema.json
  risk-tasks.txt      always high-risk tasks
  risk-paths.txt      path regexes that upgrade a task
docs/
  OPERATIONS.md       owner-editable rules
  TECH-DEBT.md
  orders/_TEMPLATE.md
```

## Install

```bash
kit/bootstrap.sh /path/to/repo      # never overwrites existing files
```

Then edit `.review/config.env`. The one hard requirement: `TEST_CMD` must accept test file paths as
arguments and write JUnit XML into `$REPORT_DIR`. Examples:

| Stack | TEST_CMD |
|---|---|
| Vitest | `pnpm exec vitest run --maxWorkers=1 --reporter=default --reporter=junit --outputFile="$REPORT_DIR/junit.xml"` |
| Jest | `JEST_JUNIT_OUTPUT_DIR="$REPORT_DIR" npx jest --runInBand --reporters=default --reporters=jest-junit` |
| pytest | `pytest -p no:cacheprovider --junitxml="$REPORT_DIR/junit.xml"` |
| Go | `gotestsum --junitfile "$REPORT_DIR/junit.xml" --` (pass packages, adapt selection) |

Reviewer pins can be overridden per run: `CODEX_MODEL=… CLAUDE_REVIEW_MODEL=… .review/pipeline.sh …`.

## Run

```bash
# dispatcher checkout: clean, detached at the base (main, or PROOF_BASE for a wave base)
git -C ~/repo switch --detach origin/main
.review/pipeline.sh M1-T1 /abs/path/to/worktree > .review/tmp/M1-T1.out 2>&1 &
```

Outputs: `.review/tmp/proof-<task>-<sha7>.{log,scope.json,check.json}`, summary
`.review/tmp/pipeline-<task>-<sha7>.txt`, reviewer errors in `.review/tmp/details/`, records in
`docs/review/<task>[-claude]-r<N>.{json,md}` (committed on the task branch only after a pass;
`PIPELINE_COMMIT=0` disables).

Exit codes everywhere: 0 pass, 1 blocked, 2 could not run.

## Owner files (dispatcher checkout only; commit them on the base first)

`docs/review/<task>-owner.md`:

```
Waived AC: AC3 "<text of the partial AC>"
Proof waiver: <test file | AC<n> | violation key>
```

Never waivable: AC `missing`, P0, P1.

## What it deliberately does not do

- No automatic fallback to the full suite. Full regression is a separate final-gate run.
- No merge. Merging stays with the coordinator (normal) or the owner (risk).
- No model reads or summarises the proof log for the gate; reviewers get a digest as evidence only.
