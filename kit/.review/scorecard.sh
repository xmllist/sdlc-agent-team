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

jq -s --argjson cap "$ROUND_CAP" '
  map(select(.task and .round and .findings))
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
