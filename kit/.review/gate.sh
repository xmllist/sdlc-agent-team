#!/usr/bin/env bash
# Gate on the review records for one HEAD. Uses the dispatcher's owner file only.
#   block: any P0/P1 in any record for this HEAD; any AC "missing"; any AC "partial" not waived;
#          a record that omits an AC of the order or rates an unknown one;
#          a required reviewer without a record for this HEAD; round above ROUND_CAP without an
#          owner extension line "R<n> extended by owner" in the order.
# Usage: .review/gate.sh <task> <worktree> <normal|risk>     Exit 0 = pass, 1 = blocked, 2 = could not run.
source "$(dirname "$0")/lib.sh"
task="${1:?usage: gate.sh <task> <worktree> <normal|risk>}"; check_task "$task"
wt="$(worktree_of "${2:?worktree}")"; kind="${3:?kind}"
need jq
head="$(git -C "$wt" rev-parse HEAD)"
order="$(order_file "$wt" "$task")"
owner="$DISPATCHER/$REVIEW_DIR/$task-owner.md"
waived_acs="$( [[ -f "$owner" ]] && sed -nE 's/^Waived AC: *(AC[0-9]+).*/\1/p' "$owner" | sort -u | paste -sd' ' - || true)"
reasons=()

records=()
for f in "$wt/$REVIEW_DIR/$task"-r*.json "$wt/$REVIEW_DIR/$task"-claude-r*.json; do
  [[ -f "$f" ]] && [[ "$(jq -r '.head // ""' "$f")" == "$head" ]] && records+=("$f")
done
has() { local f; for f in "${records[@]:-}"; do [[ "$(jq -r .reviewer.tool "$f" 2>/dev/null)" == "$1" ]] && return 0; done; return 1; }
primary=codex
[[ "${REVIEW_TRANSPORT:-cli}" == 9router ]] && primary=9router
has "$primary" || reasons+=("no $primary record for HEAD ${head:0:7}")
[[ "$kind" == risk ]] && ! has claude && reasons+=("risk task: no claude record for HEAD ${head:0:7}")

for f in "${records[@]:-}"; do
  [[ -z "$f" ]] && continue
  name="$(basename "$f")"
  valid_coverage "$order" <"$f" || reasons+=("$name: AC coverage does not match the order")
  p01="$(jq '[.findings[] | select(.severity=="P0" or .severity=="P1")] | length' "$f")"
  [[ "$p01" -gt 0 ]] && reasons+=("$name: $p01 P0/P1")
  while IFS=$'\t' read -r ac status; do
    num="$(grep -oE '^AC[0-9]+' <<<"$ac" || true)"
    if [[ "$status" == missing ]]; then reasons+=("$name: $num missing (never waivable)")
    elif [[ "$status" == partial && " $waived_acs " != *" $num "* ]]; then reasons+=("$name: $num partial")
    fi
  done < <(jq -r '.ac_coverage[] | select(.status!="covered") | [.ac, .status] | @tsv' "$f")
  round="$(jq -r '.round // 0' "$f")"
  if [[ "$round" -gt "$ROUND_CAP" ]] && ! grep -qE "^.*R${round}\b.*extended by owner" "$order"; then
    reasons+=("$name: round $round above cap $ROUND_CAP without owner extension in the order")
  fi
done

if [[ ${#reasons[@]} -eq 0 ]]; then echo "gate: pass (${#records[@]} records, waived: ${waived_acs:-none})"; exit 0; fi
printf 'gate: blocked\n'; printf '  - %s\n' "${reasons[@]}"; exit 1
