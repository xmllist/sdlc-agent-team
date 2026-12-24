# sdlc-agent-team

A Claude Code skill and starter kit for running software delivery with a team of AI agents under
one human owner, built for high-risk domains (money, security, data).

- **Coordinator** (Claude Opus) picks tasks, writes orders, runs the pipeline, opens PRs.
- **Builders** (worker agents, one worktree per task) write red tests from acceptance criteria, then code.
- **Two independent reviewers from different vendors** (Codex CLI + Claude/Fable, pinned models,
  read-only, JSON verdicts) for high-risk tasks; one for normal tasks.
- **Proof without a model**: a script runs related tests on a fixed committed HEAD; an anti-tampering
  checker verifies every AC has a passing test and nothing was skipped or deleted.
- **Locked test oracle**: red AC tests are committed first and a `PreToolUse` hook blocks builders from editing them.
- **Risk tiers 0/1/2** and atomic PRs (≤ 400 changed lines by default).
- **Local checks** with phase timings and bounded reviewers. Projects can verify a single STATUS
  update against the merged pull request and their board tests in under 30 seconds.
- **Owner** approves only high-risk merges, UI, irreversible actions and business decisions.

Distilled from a real project (Nov–Dec 2026: 150+ PRs, 300+ review rounds)
## Layout

| Path | What |
|---|---|
| `SKILL.md` | The process (Vietnamese): principles, roles, task loop, wave mode, round cap, non-convergence and performance stop rules |
| `references/templates.md` | Order, brief, PR, TD row, owner question templates |
| `references/case-study-thuhochiho.md` | Numbers, failures and owner rulings that shaped the rules |
| `references/external-ai-native-sdlc.md` | Mapping to the "AI-native SDLC" article (eldan.ai): artifacts, 5-layer review funnel, risk tiers, locked oracle, scorecard |
| `kit/` | Files to copy into a new repo: `.review/` scripts and `docs/` templates — see `kit/README.md` |

## Use

As a skill: clone into `~/.claude/skills/sdlc-agent-team`. Claude Code loads it when you talk about
agent SDLC, orders, pipelines, independent review or wave PRs.

For a new project:

```bash
~/.claude/skills/sdlc-agent-team/kit/bootstrap.sh /path/to/repo
```

Requirements: git, bash, jq, node ≥ 18, `codex` CLI and/or `claude` CLI for reviewers.
The optional [STATUS check](kit/README.md#merge-status) uses the GitHub CLI and Node 22+.
Select a [model for each step](kit/README.md#choose-models-by-step) in `.review/config.env`.
Direct GLM review uses Python 3.11+. Run the kit regressions locally with
`node --test tests/local-pipeline.test.mjs` on Node 22+ and Python 3.11+.
