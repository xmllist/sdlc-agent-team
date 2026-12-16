# REVIEW.md — review checklist

Repo-committed checklist read by every fresh-context reviewer. `review.sh` appends the base's copy
(the dispatcher checkout), never the candidate's, so a change cannot rewrite its own checklist.
Changing this file is a risk-tier change. Keep it short; turn any item that keeps recurring into a
lint rule or check and delete it here.

## Bugs
- Each AC is met by behaviour, not by a test that mirrors the code.
- Boundaries: empty, whitespace, 0/1/max±1, wrong JSON type, future timestamps, Unicode.
- Errors are surfaced with a distinct code; nothing is swallowed; retries are idempotent.
- State is re-read at decision time; concurrent writers lock the same key.

## Security
- Authorization on every path, including list/export; no cross-tenant read or write.
- Inputs validated at the boundary; no injection (SQL, shell, template, path).
- No secret, key or real personal data in code, tests, fixtures or logs.

## Compliance and data
- Money in integer minor units; audit written exactly once per successful state change.
- Schema, state machine or migration changes carry the ADR and PLAN update the project requires.

## Slop
- No rationalisation comments ("kept for compatibility") instead of fixing the cause.
- No abstraction, helper folder or option the AC does not need; no dead code; no untracked TODO.
- Copies of an existing hack count as a finding: the repo is every agent's context.

## Output discipline
- Every finding: file, line, concrete failure scenario. No scenario, no finding.
- At most 5 nits.
