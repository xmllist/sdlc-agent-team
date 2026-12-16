#!/usr/bin/env bash
# Risk-tiered release gate (stage 5, Deploy). No model. Reads only committed state at <to>.
#   tasks:  tasks whose review records (<task>[-reviewer]-rN.json) changed in <from>..<to>
#   every task: latest record per reviewer at <to> has no P0/P1 and no AC "missing"
#   tier:   2 if any task is in risk-tasks.txt, has a second-reviewer record (<task>-<name>-rN), or the range touches risk-paths.txt
#   tier 2: the release note at <to> has non-placeholder "## Rollback", "## Full regression",
#           "## Telemetry watch" and a line "Approved by owner: <YYYY-MM-DD ...>"
# Usage: .review/release.sh <from-ref> <to-ref> [docs/releases/<name>.md]
# Exit 0 = may deploy, 1 = blocked, 2 = could not run.
source "$(dirname "$0")/lib.sh"
from="${1:?usage: release.sh <from> <to> [note]}"; to="${2:?to}"; note="${3:-}"
need jq
R() { git -C "$DISPATCHER" "$@"; }
R rev-parse -q --verify "$from^{commit}" >/dev/null || die "not a commit: $from"
R rev-parse -q --verify "$to^{commit}" >/dev/null || die "not a commit: $to"
tre="${TASK_RE#^}"; tre="${tre%\$}"
# Tasks = those whose review records were added or changed in the range (commit messages name too many ids).
tasks="$(R diff --name-only "$from" "$to" -- "$REVIEW_DIR" | sed 's#.*/##' | sed -nE 's/-([a-z]+-)?r[0-9]+\.json$//p' | grep -E "^${tre}$" | sort -u || true)"
reasons=(); tier=0; tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

files="$(R diff --name-only "$from" "$to")"
pat="$({ grep -vE '^[[:space:]]*(#|$)' "$DISPATCHER/${RISK_PATHS_FILE:-.review/risk-paths.txt}" 2>/dev/null || true; } | paste -sd'|' -)"
[[ -n "$pat" ]] && grep -qE "$pat" <<<"$files" && { tier=2; echo "INFO range touches a risk path"; }
[[ -n "$files" && $tier -lt 2 ]] && grep -vqE "$TIER0_PATHS_RE" <<<"$files" && tier=1

code="$(grep -vE "$TIER0_PATHS_RE" <<<"$files" || true)"
[[ -z "$tasks" && -n "$code" ]] && reasons+=("code changes in $from..$to but no review record changed")
for t in $tasks; do
  grep -qE "^${t}([[:space:]]|$)" "$DISPATCHER/${RISK_TASKS_FILE:-.review/risk-tasks.txt}" 2>/dev/null && tier=2
  recs="$(R ls-tree --name-only "$to" "$REVIEW_DIR/" | sed 's#.*/##' | grep -E "^${t}(-[a-z]+)?-r[0-9]+\.json$" || true)"
  if [[ -z "$recs" ]]; then reasons+=("$t: no review record at ${to}"); continue; fi
  for who in "" $(sed -nE "s/^${t}(-[a-z]+)-r[0-9]+\.json$/\1/p" <<<"$recs" | sort -u); do
    last="$(grep -E "^${t}${who}-r[0-9]+\.json$" <<<"$recs" | sed -E 's/.*-r([0-9]+)\.json/\1 &/' | sort -n | tail -1 | cut -d' ' -f2 || true)"
    [[ -z "$last" ]] && continue
    [[ -n "$who" ]] && tier=2
    R show "$to:$REVIEW_DIR/$last" >"$tmp/r.json"
    p01="$(jq '[.findings[] | select(.severity=="P0" or .severity=="P1")] | length' "$tmp/r.json")"
    miss="$(jq '[.ac_coverage[] | select(.status=="missing")] | length' "$tmp/r.json")"
    part="$(jq '[.ac_coverage[] | select(.status=="partial")] | length' "$tmp/r.json")"
    [[ "$p01" -gt 0 ]] && reasons+=("$last: $p01 P0/P1")
    [[ "$miss" -gt 0 ]] && reasons+=("$last: $miss AC missing")
    echo "task $t: $last P0/P1=$p01 missing=$miss partial=$part"
  done
done

echo "INFO release tier: $tier"
if [[ $tier -eq 2 ]]; then
  if [[ -z "$note" ]]; then reasons+=("tier 2 release needs a release note (docs/releases/_TEMPLATE.md)")
  elif ! R show "$to:$note" >"$tmp/note.md" 2>/dev/null; then reasons+=("release note $note is not committed at $to")
  else
    for h in "Rollback" "Full regression" "Telemetry watch"; do
      # Non-empty after dropping <placeholder> blocks, which may span several lines.
      section "$tmp/note.md" "$h" | awk '/^[[:space:]]*</ { p = 1 } p { if (/>[[:space:]]*$/) p = 0; next } NF { f = 1 } END { exit !f }' || reasons+=("release note: '## $h' is empty or placeholder")
    done
    approved="$(sed -nE '/^Approved by owner:/{s/^Approved by owner: *([0-9-]*).*/\1/;p;q;}' "$tmp/note.md")"
    valid_date "$approved" || reasons+=("release note: no 'Approved by owner: <YYYY-MM-DD>' line with a real date")
  fi
fi

if [[ ${#reasons[@]} -eq 0 ]]; then echo "release: pass (tier $tier, $(wc -w <<<"$tasks" | tr -d ' ') tasks)"; exit 0; fi
echo "release: blocked"; printf '  - %s\n' "${reasons[@]}"; exit 1
