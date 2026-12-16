# Operations — owner-editable rules

The coordinator reads this file at the start of every session. When the owner changes a rule, edit
it here, add a line to §11, and update agent memory. Rules on paper must match what is done.

## 1. Roles

| Role | Who | Notes |
|---|---|---|
| Owner | <name> | Merges risk tasks, UI, irreversible or outward actions; business/legal decisions |
| Coordinator | Claude Opus, main session | Picks tasks, writes orders, runs pipeline, opens PRs, merges normal tasks |
| Builder | Strongest available Claude model as a worker; Codex worker for normal tasks when Claude tokens run low | One worktree and branch per task |
| Reviewer 1 | Codex CLI, pinned in `.review/config.env` | Every task |
| Reviewer 2 | Claude (Fable) via `claude -p --restricted` | Risk tasks |
| Technical decider | Fable agent | Open questions first; owner only if Fable is unsure |

## 2. Task lifecycle

0. Per milestone, with the owner: `docs/intent/<Mx>.md` from `_TEMPLATE.md` (problem, success
   metric, kill date, real vs assumed constraints, verification first). Stage 1, Plan.
1. Pick from `docs/PLAN.md` in order; 2–3 tasks in parallel. Normal tasks go in slices of 3–5.
2. Write the order from `docs/orders/_TEMPLATE.md` (stage 2, Design: the order is the spec); AC
   verbatim from PLAN; `Intent:` line points at the milestone intent.
3. Open questions → Fable → `## Rulings`.
4. Brief the builder. Every brief and message starts with
   `Task: <id> | Worktree: <absolute path> | Dispatch: <id>`; the worker refuses a mismatched task.
5. Builder first commits `docs/orders/<task>.plan.md` (stage 3, Build; `_PLAN_TEMPLATE.md`); the
   coordinator reads it and stops a wrong approach before code. Preflight fails if code precedes it.
   Builder commits red tests from AC; coordinator runs `.review/oracle.sh lock <task> <worktree>`;
   builder implements with the guard hook active (cannot edit locked tests, secrets or run one-way
   commands). A wrong test is reported, never edited; only the owner unlocks.
6. Coordinator checks Known traps, then `.review/pipeline.sh <task> <worktree>` in the background.
7. Fix P0/P1, fix or answer P2, rerun. See §4 for the round cap.
8. PR with before/after evidence. Normal: coordinator merges. Risk: owner merges (batched 2–3).
9. Delete the branch only after the PR state is MERGED. Update `docs/STATUS.md`.

## 3. Risk tiers

| Tier | When | Proof | Reviewers | Merge | Release |
|---|---|---|---|---|---|
| 0 reversible | every path matches `TIER0_PATHS_RE` | none | 1 model | coordinator on green CI | records only |
| 1 normal | everything else | related | Codex | coordinator | records only |
| 2 one-way door | `risk-tasks.txt` or a `risk-paths.txt` path (auth, money, schema, secrets, deploy, `REVIEW.md`, `.review/`) | related + locked oracle | Codex + Claude | owner | release note: rollback, full regression, telemetry watch, owner approval |

Tier 0 skips intent and plan checks. Tiers 1–2 need both (`INTENT_REQUIRED`, `PLAN_REQUIRED`).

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

## 6. CI

<hosted or self-hosted; OS; worker count. Local results are not hosted checks. Wave PRs may fail a
single-task gate; owner merges by exception and the PR says so.>

## 7. Decisions and questions

Fable first; owner only for business, legal, money merges, UI and irreversible actions. Ask in plain
messages; never block running workers on a question.

## 8. Data and UI

Synthetic data only. UI shows production-like data, no "test"/"demo" wording.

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
| Tier 0 paths | docs, *.md | `.review/config.env` `TIER0_PATHS_RE` | No proof, one model review |
| Secret / one-way-door patterns | see config | `.review/config.env` | guard.sh hook |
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
