# UI map

One row per screen. The design source can be any tool; write the reference so a person can open it:

| Ref form | Example |
|---|---|
| Local image or file in the repo | `docs/design/mock/S01-login.png` |
| Tool node | `figma:<fileKey>/<nodeId>`, `pen:<file>.pen#<nodeId>`, `sketch:<doc>/<artboard>` |
| URL | `https://…` (internal design viewer) |

Preflight checks local paths exist; tool refs and URLs are recorded, not fetched. Screen IDs are the
keys used in orders (`## Design`) and evidence file names.

| Screen | Route / entry | Design ref | Required states | Widths | Status |
|---|---|---|---|---|---|
| S01 | /login | docs/design/mock/S01-login.png | default, error, loading | 390, 1440 | designed |

Status: designed → built (task id) → accepted (owner, date). Divergences live in each task's
`docs/evidence/<task>/divergences.md`, not here.

## Rules

- Design first: a screen is built only from a row here with a design ref.
- Shell first: layout, navigation and shared components ship before individual screens.
- Every list or form shows its empty, error and loading state; the order names which apply.
- Synthetic data that looks like production. No "test", "demo", "lorem" or placeholder copy on screen.
- Build to the design; any deliberate difference is a divergence row with a reason, never silent.
