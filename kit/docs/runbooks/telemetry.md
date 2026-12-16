# Telemetry loop (stage 6, Maintain)

Status: skeleton. `.review/telemetry.sh` is tested on synthetic CSV only. Wire a real metrics export
before relying on it; until then this runbook is the agreed behaviour, not a running system.

## Metrics

Each release note's `## Telemetry watch` names the metrics; the intent's success metric is always one
of them. Export one CSV row per metric per sample: `metric,timestamp,value` (synthetic in dev).
Typical: error rate, p95 latency, failed jobs, queue depth, memory, startup time, bundle size.

## Levels

| Level | Trigger | Who | Action |
|---|---|---|---|
| ok | \|z\| < 1 | — | nothing |
| log | 1 ≤ \|z\| < 2 | scheduled job | append one line to `docs/telemetry/log.md` (metric, value, z, release) |
| diagnose | 2 ≤ \|z\| < 3 | read-only agent | write `docs/incidents/<date>-<metric>.md`: timeline, releases in window, hypotheses with evidence, next check; no code change |
| act | \|z\| ≥ 3 | coordinator | either a fix PR through the normal pipeline (tier set by its diff) or the rollback pre-approved in the release note; any other rollback or prod operation goes to the owner |

Two consecutive `log` samples on the same metric count as `diagnose`. A metric that is `act` for a
money, auth or data path pages the owner immediately; the agent never runs an un-listed prod command
(guard.sh `DENY_CMD_RE`).

## Schedule

`.review/telemetry.sh <csv>` on a timer (cron or CI schedule). Exit 1 starts the diagnose/act path.
Review the thresholds and the metric list at each milestone end together with the scorecard.
