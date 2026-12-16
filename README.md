# sdlc-agent-team

A Claude Code skill and starter kit for running software delivery with a team of AI agents under
one human owner, built for high-risk domains (money, security, data).

- **Coordinator** (Claude Opus) picks tasks, writes orders, runs the pipeline, opens PRs.
- **Builders** (worker agents, one worktree per task) write red tests from acceptance criteria, then code.
- **Two independent reviewers from different vendors** (Codex CLI + Claude/Fable, pinned models,
  read-only, JSON verdicts) for high-risk tasks; one for normal tasks.
- **Proof without a model**: a script runs related tests on a fixed committed HEAD; an anti-tampering
  checker verifies every AC has a passing test and nothing was skipped or deleted.
- **Owner** approves only high-risk merges, UI, irreversible actions and business decisions.

Distilled from a real project (Nov–Dec 2026: 150+ PRs, 300+ review rounds) — see
`references/case-study-thuhochiho.md` (Vietnamese).

## Layout

| Path | What |
|---|---|
| `SKILL.md` | The process (Vietnamese): principles, roles, task loop, wave mode, round cap, non-convergence and performance stop rules |
| `references/templates.md` | Order, brief, PR, TD row, owner question templates |
| `references/case-study-thuhochiho.md` | Numbers, failures and owner rulings that shaped the rules |
| `kit/` | Files to copy into a new repo: `.review/` scripts and `docs/` templates — see `kit/README.md` |

## Use

As a skill: clone into `~/.claude/skills/sdlc-agent-team`. Claude Code loads it when you talk about
agent SDLC, orders, pipelines, independent review or wave PRs.

For a new project:

```bash
~/.claude/skills/sdlc-agent-team/kit/bootstrap.sh /path/to/repo
```

Requirements: git, bash, jq, node ≥ 18, `codex` CLI and/or `claude` CLI for reviewers.
