# Design <Mx> — <one-line title>

Stage 2 (Design) artifact, one per milestone, written after `docs/intent/<Mx>.md` and before the first
order. Orders link to it with `Design: docs/design/<Mx>.md`; each order is the task-level spec cut
from this document. Keep diagrams as text (Mermaid, ASCII) so reviewers and diffs can read them.
A decision that is hard to reverse gets an ADR (`docs/adr/_TEMPLATE.md`) and a link here.

Intent: docs/intent/<Mx>.md
Status: draft | approved <YYYY-MM-DD> by <owner or Fable ruling>

## Context
<What exists today that this milestone changes; links to modules and earlier designs.>

## Architecture
<Components, boundaries and the flow of one request end to end. Text diagram.>

```mermaid
flowchart LR
  A[Client] --> B[API] --> C[(DB)]
```

## Data model
| Entity / table | Key fields | Owner module | Change (new / altered / none) |
|---|---|---|---|

Money in integer minor units; IDs and timestamps owned by the database where the project requires it.

## State machines
| Machine | From | Event | To | Guard | Side effect (audit, message) |
|---|---|---|---|---|---|

Every state has an exit or is terminal; every rejected transition has its own error code.

## Contracts
<API endpoints, events, files: name, request/response shape, error codes, idempotency key,
versioning. Link to the schema file if one exists.>

## UI
<Only when the milestone has screens: list screen IDs from docs/design/ui-map.md and the design
source (any tool). Omit otherwise.>

## Invariants
- INV1: <checkable statement covering a whole family of cases; orders copy the ones they touch>

## Alternatives considered
| Option | Why not |
|---|---|

## Risks and verification
- <risk> → <test, eval, fixture or telemetry that catches it>

## ADRs
- docs/adr/<NNNN>-<slug>.md — <decision>

## Task cut
| Task | Scope (one line) | Tier | Depends on |
|---|---|---|---|
