# ADR <NNNN> — <decision in a few words>

File name: `docs/adr/<NNNN>-<slug>.md`, numbered in order; never renumber. Required when a diff
touches `ADR_TRIGGER_RE` (migrations, schema, state machines by default): the same diff adds or edits
an ADR, or the order names an existing one with `ADR: docs/adr/<file>.md`.

Status: proposed | accepted <YYYY-MM-DD> | superseded by <NNNN>
Deciders: <owner | Fable ruling Rn | coordinator>
Design: docs/design/<Mx>.md

## Context
<The forces: requirement, constraint, incident or review finding that made a decision necessary.>

## Decision
<What we do, stated so a reviewer can check a diff against it.>

## Consequences
- <what becomes easier, harder, forbidden; migration or rollback impact>

## Alternatives
| Option | Why not |
|---|---|
