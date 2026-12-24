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
  bounded.mjs         apply a deadline to a command and its child process group
  check-status.mjs    verify a single merge update against GitHub and the trusted board suite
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

## Choose models by step

Set pins in the dispatcher's `.review/config.env` or pass them as environment variables for one
run. Use `.review/model.sh build` to print the effective model for the builder. The coordinator
passes each resolved model to the agent launcher. The pipeline launches the review steps directly.

| Step | Setting | Default |
|---|---|---|
| `plan`, `design` | `PLAN_MODEL`, `DESIGN_MODEL` | `CODEX_MODEL` |
| `test-author`, `build`, `fix` | `TEST_AUTHOR_MODEL`, `BUILD_MODEL`, `FIX_MODEL` | `CODEX_MODEL` |
| `docs-review`, `code-review`, `risk-review` | `DOCS_REVIEW_MODEL`, `CODE_REVIEW_MODEL`, `RISK_REVIEW_MODEL` | `CODEX_MODEL` |
| `second-review`, `ui-review` | `SECOND_REVIEW_MODEL`, `UI_REVIEW_MODEL` | `CLAUDE_REVIEW_MODEL` |
| `release`, `maintain` | `RELEASE_MODEL`, `MAINTAIN_MODEL` | `CODEX_MODEL` |

Use distinct model vendors for risk reviews. For a custom alias set its `*_REVIEW_VENDOR`
to the actual vendor, for example `SECOND_REVIEW_VENDOR=anthropic`. Check the resolved value
with `.review/model.sh risk-review --vendor`. The second reviewer and UI critic run through Claude
CLI. Proof, STATUS verification and gate decisions run as scripts. The release and maintenance
pins cover the agents writing release notes and diagnosing incidents.

For direct GLM review, use Python 3.11+ and the `9router` provider in
`${REVIEW_CODEX_HOME:-~/.codex-review}/config.toml`. It must have `base_url` set to
`http://127.0.0.1:20128/v1` and a local `experimental_bearer_token`. Keep secrets outside Git.

```bash
REVIEW_TRANSPORT=9router DOCS_REVIEW_MODEL=glm/glm-5.3 \
  CODE_REVIEW_MODEL=glm/glm-5.3 RISK_REVIEW_MODEL=glm/glm-5.3 \
  DOCS_REVIEW_TIMEOUT_SECONDS=120 CODE_REVIEW_TIMEOUT_SECONDS=120 \
  .review/pipeline.sh M1-T1 /abs/path/to/worktree
```

The adapter sends one request with the diff, task context, available policy files and proof digest.
Policy files come from the dispatcher commit. `docs/PLAN.md` is cut to its invariants, threat model
and the blocks about the task; a PLAN without those headings is sent whole. The summary prints
`primary usage:` with the provider's token counts, or says that the provider returned none.
It requests a direct JSON response, checks the returned model, completion status, schema and ACs,
and has a 120 second budget. The default CLI transport uses 45 seconds for docs, 120 for code
and UI critique, and 300 for risk and second review. Each review step accepts its own
`*_TIMEOUT_SECONDS` in place of `*_MODEL`. Step overrides take precedence over
`REVIEW_TIMEOUT_SECONDS`, then transport defaults. Timeout blocks the run and writes diagnostics.

## Run

```bash
# dispatcher checkout: clean, detached at the base (main, or PROOF_BASE for a wave base)
cd ~/repo
git switch --detach origin/main
VITEST_MAX_WORKERS=1 PROOF_SCOPE=related .review/pipeline.sh M1-T1 /abs/path/to/worktree
```

Lock the oracle after the builder commits the red AC tests, before any implementation:

```bash
.review/oracle.sh lock M1-T1 /abs/path/to/worktree     # dispatcher record + worktree list for guard.sh
```

Tiers (`risk_kind`): `tier0` (Markdown or README by default, whitespace check and one content
review), `normal`, `risk` (risk-tasks.txt or a risk path: two reviewers, owner merges). Preflight fails
diffs above `MAX_DIFF_LINES` (tests excluded) unless the order has `Large diff: <reason> (owner <date>)`.

Outputs: `.review/tmp/proof-<task>-<sha7>.{log,scope.json,check.json}`, summary
`.review/tmp/pipeline-<task>-<sha7>.txt`, reviewer errors in `.review/tmp/details/`, records in
`docs/review/<task>[-claude]-r<N>.{json,md}` (committed on the task branch only after a pass;
`PIPELINE_COMMIT=0` disables).

Exit codes everywhere: 0 pass, 1 blocked, 2 could not run.

Run CI locally. Put the base and HEAD, command, selected tests, time per phase, total time and any
blockers from the summary in the PR. Related proof combines changed tests, mapped AC tests and
listed regressions once. It reports missing regression paths together before starting the runner.

Every `AC<n>` in the order needs a mapped test under `## AC tests` and a rating in the verdict.
Preflight and proof-check stop on an unmapped or unknown AC, and the review step rejects a verdict
that omits or adds one. The owner can waive a mapping with `Proof waiver: AC<n>` in
`docs/review/<task>-owner.md` on the dispatcher, but not a row for an AC outside the order.

## Merge status

Opt in on the trusted base only for projects with a four-column `docs/STATUS.md` table, a
Node test file for the board, Node 22+ and authenticated read access through `gh`.
Set these in `.review/config.env` and commit the settings and suite before using this route.

```bash
STATUS_REPO='owner/repo'
STATUS_TEST_FILE='scripts/status-board.test.mjs'
```

Run the same pipeline command with the existing task ID. The diff must contain exactly one
changed row between the two markers. For example, change the second line below to
`| M1-T1 Search | merged | r1 | #17 |`.

```markdown
<!-- status-board:start -->
| M1-T1 Search | review-passed | r1 | — |
<!-- status-board:end -->
```

The checker compares the committed base and candidate rows. Allowed prior states are
`registered`, `in-review` and `review-passed`. Use LF endings and plain text cells without
embedded pipes, and end each row at the closing pipe. Preserve the title and
review round. To replace an earlier PR number, append it to the title as ` (#12)`. Both PRs
must verify. Each PR needs an exact task scope such as `feat(M1-T1): search`, a merged state,
the configured default branch and a merge commit in the base history. Each query gets 9 seconds.
The whole check must finish in under 30 seconds, including preflight.
Keep the summary as PR evidence. This route creates no model review record.

The suite runs from the trusted base, where a relative `docs/STATUS.md` points to the old board.
The pipeline sets `STATUS_BOARD_PATH` to the absolute path of the proposed board. For example,
save this test as `scripts/status-board.test.mjs` on the base.

```js
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

test('merged tasks reference a pull request', () => {
  const path = process.env.STATUS_BOARD_PATH;
  assert.ok(path, 'STATUS_BOARD_PATH is required');
  const board = readFileSync(path, 'utf8');
  const rows = board.split('\n').filter(line => /^\| [^|]+\| +merged +\|/.test(line));
  assert.ok(rows.length > 0, 'expected a merged task');
  for (const row of rows) assert.match(row, /\| +#[1-9]\d* +\|$/);
});
```

Missing evidence or a failed test blocks the update. Progress edits and mixed changes use the regular
route. Risk, UI and slice work stay outside this check. Leave `STATUS_REPO` empty to keep the
standard content review. Existing installs need to port the changed files manually because
`bootstrap.sh` preserves local customizations.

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
