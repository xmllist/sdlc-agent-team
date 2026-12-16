# Release <name> — <date>

Stage 5 (Deploy) artifact, committed before deploy. `.review/release.sh <from> <to> docs/releases/<name>.md`
checks it. Tier 0/1 releases only need the review records; a tier 2 release needs every section below.

Range: <from-ref>..<to-ref>
Tasks: <filled from release.sh output>

## Rollback
<Exact steps or command, who runs it, data effects (migrations forward-only? feature flag off?).
A rollback listed here is pre-approved for the 3σ telemetry path; anything else needs the owner.>

## Full regression
<Path of the committed full-suite log (docs/…/*.md) or CI run link, with worker count and result.>

## Telemetry watch
<Metrics, baseline window and alert owner for docs/runbooks/telemetry.md, e.g. error_rate, p95_ms.>

Approved by owner: <YYYY-MM-DD HH:MM>
