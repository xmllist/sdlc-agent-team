# Operations — owner-editable rules

The coordinator reads this file at the start of every session. When the owner changes a rule, edit
it here, add a line to §11, and update agent memory. Rules on paper must match what is done.

## 1. Roles

| Role | Who | Notes |
|---|---|---|
| Owner | <name> | Merges risk tasks, UI, irreversible or outward actions; business/legal decisions |
| Coordinator | Claude Opus, main session | Picks tasks, writes orders, runs pipeline, opens PRs, merges normal tasks |
| Builder | Strongest available Claude model as a worker; Codex worker for normal tasks when Claude tokens run low | One worktree and branch per task |
| Reviewer 1 | Codex CLI or direct GLM through 9router, pinned in `.review/config.env` | Every model review |
| Reviewer 2 | Claude (Fable) via `claude -p --restricted` | Risk tasks |
| Technical decider | Fable agent | Open questions first; owner only if Fable is unsure |

## 2. Task lifecycle

0. Per milestone, with the owner: `docs/intent/<Mx>.md` from `_TEMPLATE.md` (problem, success
   metric, kill date, real vs assumed constraints, verification first). Stage 1, Plan.
   Then `docs/design/<Mx>.md` (stage 2, Design): architecture, data model, state machines, contracts,
   UI screens, invariants, alternatives, task cut; one-way decisions get `docs/adr/<NNNN>-<slug>.md`.
   Fable reviews the design; the owner approves it for risk milestones (`Status: approved <date> by …`).
1. Register work before editing, including documentation. Check PLAN, STATUS, orders, branches and
   open PRs. Reuse the ID for the same work. For new work add the next free ID and AC to PLAN,
   a registered row to STATUS and a matching order. Bundle them in the change PR, in the same
   commit when the plan and test ordering rules allow it. Run 2–3 tasks in parallel.
2. Write the order from `docs/orders/_TEMPLATE.md` (stage 2, Design: the order is the spec); AC
   verbatim from PLAN; `Intent:` and `Design:` lines point at the milestone artifacts. A diff touching
   schema, migrations or state machines carries an ADR (or `ADR:` names an existing one).
3. Open questions → Fable → `## Rulings`.
4. Brief the builder. Every brief and message starts with
   `Task: <id> | Worktree: <absolute path> | Dispatch: <id>`; the worker refuses a mismatched task.
   Resolve the agent for each step with `.review/model.sh <step>` from the trusted checkout.
   Use the returned pin for planning, design, test authorship, build, fixes, release notes and diagnosis.
5. Builder first commits `docs/orders/<task>.plan.md` (stage 3, Build; `_PLAN_TEMPLATE.md`); the
   coordinator reads it and stops a wrong approach before code. Preflight fails if code precedes it.
   Builder commits red tests from AC; coordinator runs `.review/oracle.sh lock <task> <worktree>`;
   builder implements with the guard hook active (cannot edit locked tests, secrets or run one-way
   commands). A wrong test is reported, never edited; only the owner unlocks.
6. Coordinator checks Known traps, then `.review/pipeline.sh <task> <worktree>` in the background.
7. Fix P0/P1, fix or answer P2, rerun. See §4 for the round cap.
8. PR with before/after evidence. Normal: coordinator merges. Risk: owner merges (batched 2–3).
9. Match the checked HEAD when merging. Confirm MERGED before deleting the branch. Update `docs/STATUS.md`.

## 3. Risk tiers

| Tier | When | Proof | Reviewers | Merge | Release |
|---|---|---|---|---|---|
| 0 documentation | every path matches `TIER0_PATHS_RE` | diff check | 1 content review | coordinator | records only |
| 0 merge status | opted-in, one existing normal task row | diff, merged PR metadata and board tests | script | coordinator | PR evidence |
| 1 normal | everything else | related | Codex | coordinator | records only |
| 2 one-way door | `risk-tasks.txt` or a `risk-paths.txt` path (auth, money, schema, secrets, deploy, `REVIEW.md`, `.review/`) | related + locked oracle | Codex + Claude | owner | release note: rollback, full regression, telemetry watch, owner approval |

Tier 0 skips intent and plan checks. Tiers 1–2 need both (`INTENT_REQUIRED`, `PLAN_REQUIRED`).

Enable the status check on the trusted base by setting `STATUS_REPO` and `STATUS_TEST_FILE`.
Use the four-column board format in the kit README. A STATUS merge update must change one existing
row to merged. The CLI checks each PR against the task, target and base history and runs the
board tests from the base with `STATUS_BOARD_PATH` pointing to the candidate board.
Missing evidence or a total of 30 seconds blocks this path.
Risk tasks and paths take precedence. Other document changes get one content review.

Atomic PRs: diff ≤ `MAX_DIFF_LINES` (400, tests excluded) or an owner `Large diff:` line in the order.

## 4. Review

- Gate: no P0/P1 from any reviewer; every AC covered. Owner may waive a `partial` AC in
  `docs/review/<task>-owner.md` (`Waived AC: AC<n> "<text>"`); never `missing`, P0 or P1.
- **Round cap: 3 by default.** Each extra round needs an owner line in the order:
  `R<n> extended by owner <date time>: <reason>`. The PR states total rounds.
- After the cap with no extension: P2/partial → `docs/TECH-DEBT.md`; P0/P1 → stop, owner decides.
- **Non-convergence**: two consecutive rounds with *new* P0/P1 in the same module or invariant → stop
  patching. Fable writes the general invariant into `## Invariants`/`## Rulings` (PLAN too if business
  changes). Builder implements it with table/property tests for the whole family, then the next round.
  The invariant round does not count against the cap.
- Reviewers never copy hashes or IDs; scripts fill them.
- **Rewrite over patch**: a tangled branch (many rounds, excuse comments) is dropped and rebuilt from a
  cleaner order with the settled invariants.
- **Deterministic over prose**: a finding category seen ≥ 3 times in `.review/scorecard.sh` becomes a
  lint rule or script check, not another line in `CLAUDE.md` (keep it under one page).

## 5. Proof

- Related scope only, `VITEST_MAX_WORKERS=1` (or your runner's equivalent). No automatic full run.
- Full regression / e2e: once, at the final project gate, with 4 workers.
- **Base other than main**: `PROOF_BASE=<sha>` (or `Base: <sha>` in the order), and run the pipeline
  from a clean dispatcher checkout detached exactly at that SHA. Never use the candidate branch as the
  dispatcher. Record the base SHA in the PR.
- External network/HTTPS tests deferred during development; keep the tests, record "not run".

### Performance tasks
- Quiet machine (no other pipeline or builder); record load average before/after.
- Median and p95 of N ≥ 7 runs after 2 warm-ups; assert on the median.
- Phase budgets in the order add up to the total budget.
- Stop and ask the owner when two consecutive rounds do not cut the median by ≥ 10 %, or the
  profile shows the remainder outside `## Files`. Options: scope-extension order, new budget, defer.
- No large-volume runs before the single unit passes 3 times in a row.

## 5b. Release (stage 5, Deploy)

Reviewers read the repo `REVIEW.md` (base copy) besides the prompt. Before a deploy:
`.review/release.sh <from> <to> [docs/releases/<name>.md]`. It finds task ids in the commit range,
checks the latest record per reviewer (no P0/P1, no AC missing) and sets the release tier. Tier 2
needs a committed release note from `docs/releases/_TEMPLATE.md` with an owner approval line.

## 5c. Maintain (stage 6)

`docs/runbooks/telemetry.md`: 1σ log, 2σ diagnose (read-only agent writes an incident note), 3σ fix
PR or the rollback pre-approved in the release note. `.review/telemetry.sh` classifies; it is a
skeleton until a real metrics export feeds it.

## 6. Local CI

Keep GitHub Actions off, including self-hosted runners. From the clean dispatcher at the base run
`VITEST_MAX_WORKERS=1 PROOF_SCOPE=related .review/pipeline.sh "$task" "$worktree"`.
Read the pipeline summary first. Record base and candidate SHA, OS, workers, command, scope,
test counts, phase and total times, reviewers and blockers in the PR. Reuse complete evidence
for identical inputs. Recheck after changes. Clean up only session-owned temporary files,
processes and worktrees on success, failure and interruption.

## 7. Decisions and questions

Fable first; owner only for business, legal, money merges, UI and irreversible actions. Ask in plain
messages; never block running workers on a question.

## 8. Data and UI

Synthetic data only. UI shows production-like data, no "test"/"demo" wording (`UI_BANNED_RE`).

UI work is tool-neutral; any design tool or plain images work.
1. Design first: every screen has a row in `docs/design/ui-map.md` with a design ref (repo image,
   `<tool>:<file>/<node>`, or URL), required states and widths. No ref, no build.
2. Shell first: layout, navigation and shared components ship before single screens; large screens
   split into stages.
3. The order's `## Design` rows name screen, ref, states (default, empty, error, loading as
   applicable) and widths. Build to the design; every deliberate difference goes into
   `docs/evidence/<task>/divergences.md` with a reason.
4. Evidence: `docs/evidence/<task>/<screen>-<state>-<width>.png`, captured from the task HEAD after the
   last UI commit (preflight checks order). Take 2–3 visual passes before calling the reviewer.
5. UI tasks (diff matches `UI_PATHS_RE`) are merged by the owner from the PR's before/after images.
   `DESIGN_CRITIC=1` adds the Claude reviewer comparing evidence with design refs; off by default.

## 9. Knobs

| Knob | Default | Where | Effect |
|---|---|---|---|
| Codex model / effort / endpoint | see config | `.review/config.env` | Reviewer 1 |
| Claude reviewer model | `claude-fable-5-2` | `.review/config.env` | Reviewer 2 |
| Round cap | 3 | `.review/config.env` `ROUND_CAP` | Gate |
| Parallel tasks | 2–3 | here | Machine load |
| Test workers | 1 scoped / 4 final gate | here | Flakiness vs speed |
| Risk lists | — | `.review/risk-*.txt` | Second reviewer, owner merge |
| Diff size cap | 400 lines | `.review/config.env` `MAX_DIFF_LINES` | Atomic PRs |
| Tier 0 paths | Markdown, README | `.review/config.env` `TIER0_PATHS_RE` | Diff check and content review |
| STATUS verification | disabled | `.review/config.env` `STATUS_REPO`, `STATUS_TEST_FILE` | Single-row merge check under 30 seconds |
| Step models | CLI defaults | `.review/config.env` `*_MODEL` | See `.review/model.sh` for available steps |
| Reviewer deadlines | CLI 45 / 120 / 300 seconds, direct GLM 120 | `*_REVIEW_TIMEOUT_SECONDS`, then `REVIEW_TIMEOUT_SECONDS` | Timeout blocks |
| Secret / one-way-door patterns | see config | `.review/config.env` | guard.sh hook |
| Design doc required | 1 | `.review/config.env` `DESIGN_REQUIRED` | Preflight `Design:` check |
| ADR trigger paths | migrations, schema, state machine | `.review/config.env` `ADR_TRIGGER_RE` | ADR required in diff |
| UI paths / banned wording | see config | `.review/config.env` `UI_PATHS_RE`, `UI_BANNED_RE` | UI evidence checks; owner merge |
| Design critic | 0 | `.review/config.env` `DESIGN_CRITIC` | Claude reviewer on UI tasks |
| Intent / plan required | 1 / 1 | `.review/config.env` `INTENT_REQUIRED`, `PLAN_REQUIRED` | Preflight artifact checks |
| Telemetry window | 30 samples | `telemetry.sh` argument | Baseline for σ levels |

## 10. Common incidents

| Symptom | Cause | Fix |
|---|---|---|
| Proof blocked: worktree dirty | Commit failed (hook, commitlint) | Commit, rerun |
| Scope includes tooling files | Base is main but tooling changed on a local base | `PROOF_BASE` + dispatcher at base |
| Reviewer blocks with no detail | Bare error code | Read `.review/tmp/details/` |
| Round after round, new edge case | Patching cases, no invariant | Non-convergence rule §4 |
| Message to wrong worker | Missing header | §2 step 4 header |

## 10b. Scorecard and failure modes

Run `.review/scorecard.sh` at each milestone end; record the numbers in STATUS. Three signals to
watch: revert rate (slop meter), time from evidence to decision (record commit → merge), and intents
past their kill date with an outcome recorded (met, killed or extended). New agent failure
modes go to `docs/IMPOSSIBLE.md`; re-test them when the builder or reviewer model changes.

## 11. Rule change log

| Date | Rule | Who |
|---|---|---|
| <date> | Initial rules from the sdlc-agent-team kit | owner |
