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
  oracle.sh           lock / unlock the red AC tests (untouchable test oracle)
  scorecard.sh        rounds, first-pass rate, reverts, evidence→decision time, kill dates, top categories
  release.sh          risk-tiered release gate over a commit range (tier 2 needs a release note)
  telemetry.sh        σ levels per metric from a CSV (skeleton; synthetic data only so far)
  review-prompt.md    reviewer prompt ({{TASK}}, {{AC}}); edit the project sentence and severities
  verdict.schema.json
  risk-tasks.txt      always high-risk tasks
  risk-paths.txt      path regexes that upgrade a task
.claude/
  hooks/guard.sh      PreToolUse: locked oracle, secrets, one-way-door commands (exit 2 blocks)
  settings.hooks.example.json   merge into .claude/settings.json of builder worktrees
REVIEW.md             repo review checklist; reviewers get the base copy (risk path)
docs/
  intent/_TEMPLATE.md stage 1: problem, success metric, kill date, constraints
  design/_TEMPLATE.md stage 2: architecture, data, state machines, contracts, UI, invariants, task cut
  design/ui-map.md    screen → design ref (any tool) → states → widths
  adr/_TEMPLATE.md    one-way decisions; required with schema/migration/state-machine diffs
  evidence/_DIVERGENCES_TEMPLATE.md  per-task screenshots + build-vs-design differences
  orders/_PLAN_TEMPLATE.md  stage 3: builder plan, committed before code
  releases/_TEMPLATE.md     stage 5: rollback, full regression, telemetry watch, owner approval
  runbooks/telemetry.md     stage 6: 1σ log / 2σ diagnose / 3σ fix PR or rollback
  OPERATIONS.md       owner-editable rules
  IMPOSSIBLE.md       agent failure modes, re-tested per new model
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

Lock the oracle after the builder commits the red AC tests, before any implementation:

```bash
.review/oracle.sh lock M1-T1 /abs/path/to/worktree     # dispatcher record + worktree list for guard.sh
```

Tiers (`risk_kind`): `tier0` (every changed path matches `TIER0_PATHS_RE`: no proof, one model
review), `normal`, `risk` (risk-tasks.txt or a risk path: two reviewers, owner merges). Preflight fails
diffs above `MAX_DIFF_LINES` (tests excluded) unless the order has `Large diff: <reason> (owner <date>)`.

Outputs: `.review/tmp/proof-<task>-<sha7>.{log,scope.json,check.json}`, summary
`.review/tmp/pipeline-<task>-<sha7>.txt`, reviewer errors in `.review/tmp/details/`, records in
`docs/review/<task>[-claude]-r<N>.{json,md}` (committed on the task branch only after a pass;
`PIPELINE_COMMIT=0` disables).

Exit codes everywhere: 0 pass, 1 blocked, 2 could not run.

## Artifact loop

| Stage | Artifact | Check |
|---|---|---|
| Plan | `docs/intent/<Mx>.md` | preflight: order `Intent:` line, filled success metric and kill date |
| Design | `docs/design/<Mx>.md`, `docs/adr/`, `docs/design/ui-map.md`; order = task spec | preflight: `Design:` line and status; ADR for schema/state-machine diffs; UI rows, evidence per screen × state × width captured after the last UI commit, divergences, no demo wording |
| Build | `docs/orders/<task>.plan.md` + guard hook | preflight: plan commit precedes first code commit |
| Test | proof + locked oracle | run-proof, proof-check |
| Deploy | `REVIEW.md` + `docs/releases/<name>.md` | review.sh, gate.sh, release.sh |
| Maintain | `docs/runbooks/telemetry.md` | telemetry.sh (skeleton), scorecard signals |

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
