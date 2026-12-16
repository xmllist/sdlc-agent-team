#!/usr/bin/env bash
# Scorecard from committed review records and git history: numbers, not impressions.
#   per task: rounds, first-round pass, P0/P1/P2 totals
#   overall:  mean rounds, first-pass rate, tasks over the round cap, revert rate (last N days),
#             most frequent finding categories → candidates for deterministic lint/check rules
# Usage: .review/scorecard.sh [days=30]    Reads docs/review/*.json in the current checkout.
source "$(dirname "$0")/lib.sh"
days="${1:-30}"
need jq
dir="$DISPATCHER/$REVIEW_DIR"
shopt -s nullglob
records=("$dir"/*-r[0-9]*.json)
[[ ${#records[@]} -gt 0 ]] || die "no review records in $dir"

jq -n --argjson cap "$ROUND_CAP" --arg tre "$TASK_RE" '
  [inputs | . + {
      # The file name is what release.sh and the gate trust; the JSON body is reviewer output.
      task: (input_filename | sub(".*/"; "") | sub("-([a-z]+-)?r[0-9]+\\.json$"; "")),
      round: (input_filename | capture("-r(?<n>[0-9]+)\\.json$").n | tonumber)}]
  | map(select((.task | test($tre)) and .round and (.findings | type == "array")))
  | group_by(.task)
  | map({
      task: .[0].task,
      rounds: (map(.round) | max),
      first_pass: ((map(select(.round == 1)) | map([.findings[] | select(.severity=="P0" or .severity=="P1")] | length) | add // 1) == 0),
      p01: ([.[].findings[] | select(.severity=="P0" or .severity=="P1")] | length),
      p2: ([.[].findings[] | select(.severity=="P2")] | length),
      cats: [.[].findings[] | select(.severity != "nit") | .category]
    })
  | {
      tasks: length,
      mean_rounds: ((map(.rounds) | add) / length * 10 | round / 10),
      first_pass_rate: ((map(select(.first_pass)) | length) / length * 100 | round),
      over_cap: [.[] | select(.rounds > $cap) | "\(.task) (\(.rounds))"],
      top_categories: ([.[].cats[]] | group_by(.) | map({c: .[0], n: length}) | sort_by(-.n) | .[0:5]),
      rows: .
    }' "${records[@]}" >"$TMP_DIR/scorecard.json"

since="$(date -v-"${days}"d +%F 2>/dev/null || date -d "-${days} days" +%F)"
merges="$(git -C "$DISPATCHER" log --since="$since" --first-parent --merges --oneline | wc -l | tr -d ' ')"
reverts="$(git -C "$DISPATCHER" log --since="$since" --oneline -i --grep='^revert' | wc -l | tr -d ' ')"

jq -r --arg m "$merges" --arg r "$reverts" --arg d "$days" '
  "# Scorecard",
  "",
  "| Metric | Value |", "|---|---|",
  "| Tasks with records | \(.tasks) |",
  "| Mean review rounds | \(.mean_rounds) |",
  "| First-round pass rate | \(.first_pass_rate) % |",
  "| Over round cap | \(.over_cap | length): \(.over_cap | join(", ")) |",
  "| Merges / reverts (last \($d) days) | \($m) / \($r) |",
  "",
  "## Most frequent finding categories (lint/check candidates)",
  (.top_categories[] | "- \(.c): \(.n)"),
  "",
  "## Per task", "", "| Task | Rounds | First pass | P0+P1 | P2 |", "|---|---|---|---|---|",
  (.rows | sort_by(-.rounds)[] | "| \(.task) | \(.rounds) | \(if .first_pass then "yes" else "no" end) | \(.p01) | \(.p2) |")
' "$TMP_DIR/scorecard.json"

# Time from evidence to decision: last review record commit on the merged branch → first-parent merge.
hours=()
while read -r m mt; do
  recs="$(git -C "$DISPATCHER" diff --name-only "$m^1" "$m" -- "$REVIEW_DIR" | grep -E -- '-r[0-9]+\.json$' || true)"
  [[ -z "$recs" ]] && continue
  et="$(git -C "$DISPATCHER" log -1 --format=%ct "$m^2" -- $recs 2>/dev/null || true)"
  [[ -n "$et" ]] && hours+=("$(( (mt - et) / 60 ))")   # minutes
done < <(git -C "$DISPATCHER" log --since="$since" --first-parent --merges --format='%H %ct')
echo
echo "## Signals"
echo
if [[ ${#hours[@]} -gt 0 ]]; then
  med="$(printf '%s\n' "${hours[@]}" | sort -n | awk '{a[NR]=$1} END {m = (NR%2) ? a[(NR+1)/2] : (a[NR/2]+a[NR/2+1])/2; printf "%.1f", m/60}')"
  p90="$(printf '%s\n' "${hours[@]}" | sort -n | awk '{a[NR]=$1} END {i = int(NR*0.9); if (i < 1) i = 1; printf "%.1f", a[i]/60}')"
  echo "- Evidence → decision (record commit → merge), last $days days: median ${med} h, p90 ${p90} h over ${#hours[@]} merges"
else
  echo "- Evidence → decision: no merges with review records in the last $days days"
fi

# Kill dates: intents past their kill date must record an Outcome.
today="$(date +%F)"; due=0; decided=0; open_list=()
for f in "$DISPATCHER/${INTENT_DIR:-docs/intent}"/*.md; do
  [[ -f "$f" && "$(basename "$f")" != _TEMPLATE.md ]] || continue
  kd="$(sed -nE 's/^Kill date: *([0-9]{4}-[0-9]{2}-[0-9]{2}).*/\1/p' "$f" | head -1)"
  [[ -n "$kd" && ! "$kd" > "$today" ]] || continue
  due=$((due + 1))
  if grep -qE '^Outcome: *(met|killed|extended)' "$f"; then decided=$((decided + 1)); else open_list+=("$(basename "$f" .md) ($kd)"); fi
done
echo "- Intents past kill date with an outcome: $decided/$due${open_list:+; undecided: ${open_list[*]}}"
