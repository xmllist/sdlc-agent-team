#!/usr/bin/env bash
# Independent read-only review of one task by a pinned model. Same prompt and schema for both
# reviewers so verdicts compare line by line.
# Usage: .review/review.sh <codex|claude> <task> <worktree> <base-sha> [proof-log] [step]
# Writes <worktree>/docs/review/<task>[-claude]-r<N>.{json,md}. The script, not the model, fills
# reviewer, base and head, so no model ever copies a hash.
# On a reviewer error a bounded excerpt (16 KB) is kept in .review/tmp/details/ for diagnosis.
# Exit 0 = no P0/P1 and every AC covered (before owner waivers), 1 = blocking, 2 = could not run.
source "$(dirname "$0")/lib.sh"
who="${1:?usage: review.sh <codex|claude> <task> <worktree> <base> [proof-log]}"
task="${2:?task}"; check_task "$task"
wt="$(worktree_of "${3:?worktree}")"; base="${4:?base}"; proof_log="${5:-}"
need jq
order="$(order_file "$wt" "$task")"
head="$(git -C "$wt" rev-parse HEAD)"
out_dir="$wt/$REVIEW_DIR"; mkdir -p "$out_dir" "$TMP_DIR/details"
case "$who" in
  codex) step="${6:-code-review}"; suffix="" ;;
  claude) step="${6:-second-review}"; suffix="-claude" ;;
  *) die "reviewer must be codex or claude" ;;
esac
model="$("$KIT_DIR/model.sh" "$step")"
case "$who/$step" in
  codex/docs-review) default_limit=45 ;;
  codex/code-review|claude/ui-review) default_limit=120 ;;
  codex/risk-review|claude/second-review) default_limit=300 ;;
  *) die "invalid reviewer step $step" ;;
esac
transport=cli
if [[ "$who" == codex ]]; then transport="${REVIEW_TRANSPORT:-cli}"; fi
case "$transport" in
  cli) need "$who" ;;
  9router) need python3; default_limit=120 ;;
  *) die "invalid REVIEW_TRANSPORT" ;;
esac

diff="$(git -C "$wt" diff "$base"...HEAD -- . "${DIFF_EXCLUDES[@]}")"
[[ -n "$diff" ]] || die "no diff against $base"
(( ${#diff} <= MAX_DIFF_CHARS )) || die "diff is ${#diff} chars (> $MAX_DIFF_CHARS); split the PR or exclude generated evidence"
ac="$(numbered_ac "$order")"; [[ -n "$ac" ]] || die "no AC in $order"
invariants="$(section "$order" Invariants)"
rulings="$(section "$order" Rulings)"
design_sec="$(design_rows "$order" | tr '\t' ' ')"

n=1; while [[ -e "$out_dir/${task}${suffix}-r${n}.json" ]]; do n=$((n + 1)); done
json="$out_dir/${task}${suffix}-r${n}.json"; md="${json%.json}.md"
raw="$TMP_DIR/${who}-${task}-r${n}.raw"
: >"$raw"

prompt="$(TASK="$task" AC="$ac" awk '{gsub(/\{\{TASK\}\}/,ENVIRON["TASK"]); gsub(/\{\{AC\}\}/,ENVIRON["AC"]); print}' "$KIT_DIR/review-prompt.md")"
[[ -n "$invariants" ]] && prompt+=$'\n\nInvariants the change must hold (from the order):\n'"$invariants"
[[ -n "$rulings" ]] && prompt+=$'\n\nBinding rulings recorded in the order (do not re-litigate; flag only violations):\n'"$rulings"
if [[ -n "$design_sec" ]]; then
  prompt+=$'\n\nUI design rows from the order (screen: design ref :: states :: widths):\n'"$design_sec"
  prompt+=$'\nEvidence screenshots are in '"$UI_EVIDENCE_DIR/$task"$'/ with divergences.md. If you can open images, compare each screenshot with its design ref (local refs only); report unlisted differences, missing states, broken layout at a width, and test/demo wording, under category "design". Listed divergences are not findings unless they break an AC.'
fi
# Repo checklist from the dispatcher (base) copy, so a change cannot rewrite its own checklist.
[[ -f "$DISPATCHER/REVIEW.md" ]] && prompt+=$'\n\nRepository review checklist (REVIEW.md at the base):\n'"$(cat "$DISPATCHER/REVIEW.md")"
prompt+=$'\n\nBase: '"$base"$'. HEAD: '"$head"'.'
if [[ -n "$proof_log" ]]; then
  [[ -f "$proof_log" ]] || die "proof log not found: $proof_log"
  digest="$( { head -n 30 "$proof_log"; grep -aE '(^| )(✓|×|PASS|FAIL|ok|not ok) |Tests? +[0-9]+|^## |# Finished' "$proof_log" | tail -n 400; tail -n 40 "$proof_log"; } | iconv -c -f UTF-8 -t UTF-8 )"
  prompt+=$'\n\nThe dispatcher (not the builder) ran the proof on this HEAD. Use it as runtime evidence; quote lines you rely on.\n<proof-log>\n'"$digest"$'\n</proof-log>'
fi

rc=0
timeout_key="$(tr '[:lower:]-' '[:upper:]_' <<<"$step")_TIMEOUT_SECONDS"
limit="${!timeout_key:-${REVIEW_TIMEOUT_SECONDS:-$default_limit}}"
[[ "$limit" =~ ^[1-9][0-9]{0,5}$ ]] || die "invalid REVIEW_TIMEOUT_SECONDS"
bounded=(node "$KIT_DIR/bounded.mjs" "$((limit * 1000))")
tool="$who"
if [[ "$transport" == 9router ]]; then
  tool=9router
  effort=none
  endpoint=http://127.0.0.1:20128/v1
  printf '%s\n<diff>\n%s\n</diff>\n' "$prompt" "$diff" |
    "${bounded[@]}" python3 -I "$KIT_DIR/router-review.py" "$model" "${REVIEW_CODEX_HOME:-$HOME/.codex-review}" \
      "$limit" "$(numbered_ac "$order" | wc -l)" "$DISPATCHER" "$(git -C "$DISPATCHER" rev-parse HEAD)" "$task" >"$raw" 2>"$raw.log" || rc=$?
elif [[ "$who" == codex ]]; then
  pin=(-m "$model" -c "model_reasoning_effort=\"$CODEX_EFFORT\"")
  [[ -n "$CODEX_PROVIDER" ]] && pin+=(-c "model_provider=\"$CODEX_PROVIDER\"" -c "model_providers.$CODEX_PROVIDER.base_url=\"$CODEX_ENDPOINT\"")
  if [[ -n "$REVIEW_CODEX_HOME" ]]; then
    [[ -f "$REVIEW_CODEX_HOME/config.toml" ]] || die "REVIEW_CODEX_HOME has no config.toml: $REVIEW_CODEX_HOME"
    export CODEX_HOME="$REVIEW_CODEX_HOME"
  fi
  printf '%s\n' "$diff" | "${bounded[@]}" codex exec -C "$wt" -s read-only --ephemeral "${pin[@]}" \
    --output-schema "$KIT_DIR/verdict.schema.json" -o "$raw" "$prompt" >"$raw.log" 2>&1 || rc=$?
  effort="$CODEX_EFFORT"; endpoint="${CODEX_ENDPOINT:-default}"
else
  { printf '%s\n\nYou may Read, Grep and Glob the repository. The diff follows.\n<diff>\n%s\n</diff>\n' "$prompt" "$diff"; } \
    | (cd "$wt" && "${bounded[@]}" claude -p --model "$model" --restricted --tools "Read,Grep,Glob" \
        --no-session-persistence --output-format json --json-schema "$(jq -c . "$KIT_DIR/verdict.schema.json")") \
    >"$raw" 2>"$raw.log" || rc=$?
  effort="default"; endpoint="claude-cli"
fi

# Keep the original response for diagnostics. Decode exactly one object before writing a record.
# Tokens are spent even when the verdict is rejected below.
[[ "$tool" != 9router ]] || grep -E '^usage: ' "$raw.log" || true
if [[ $rc -ne 0 ]] || ! verdict="$(jq -Rse --arg who "$who" '
  gsub("^\\s+|\\s+$"; "") |
  if startswith("```") then capture("^```(json)?\\r?\\n(?<body>[\\s\\S]+)\\r?\\n```$").body else . end |
  fromjson | if $who == "claude" then .structured_output else . end |
  select(type == "object" and (.findings | type == "array") and
    (.ac_coverage | type == "array" and length > 0) and
    (.not_checked | type == "array") and (.summary | type == "string"))
' "$raw" 2>/dev/null)" || ! valid_coverage "$order" <<<"$verdict"; then
  details="$TMP_DIR/details/${task}-${head:0:7}-${who}-r${n}.txt"
  { echo "reviewer $who exit $rc"; head -c 8192 "$raw.log" 2>/dev/null || true; echo; head -c 8192 "$raw" 2>/dev/null || true; } >"$details"
  [[ "$rc" != 124 ]] || die "$tool ($model) timed out after ${limit}s; details: $details"
  die "$tool ($model) returned no structured verdict covering every AC; details: $details"
fi

jq --arg tool "$tool" --arg step "$step" --arg model "$model" --arg effort "$effort" --arg endpoint "$endpoint" \
   --arg base "$base" --arg head "$head" --arg task "$task" --argjson round "$n" \
   '. + {task:$task, round:$round, base:$base, head:$head,
     reviewer:{tool:$tool, step:$step, model:$model, effort:$effort, endpoint:$endpoint}}' <<<"$verdict" >"$json"

{
  echo "# Review $task round $n ($who)"
  echo
  echo "Base \`${base:0:10}\` · HEAD \`${head:0:10}\` · Reviewer \`$model\` (effort \`$effort\`, endpoint \`$endpoint\`)"
  echo
  jq -r '.summary' "$json"; echo
  echo "| Sev | Category | Location | Finding | Failure scenario | Fix |"
  echo "|---|---|---|---|---|---|"
  jq -r '.findings | sort_by(.severity)[] | "| \(.severity) | \(.category) | `\(.file):\(.line)` | \(.title) | \(.failure_scenario) | \(.fix) |"' "$json"
  echo; echo "## AC coverage"
  jq -r '.ac_coverage[] | "- [\(.status)] \(.ac) — \(.evidence)"' "$json"
  echo; echo "## Not checked"
  jq -r '.not_checked[] | "- \(.)"' "$json"
} >"$md"

blocking="$(jq '[.findings[] | select(.severity=="P0" or .severity=="P1")] | length' "$json")"
uncovered="$(jq '[.ac_coverage[] | select(.status!="covered")] | length' "$json")"
echo "review: ${md#"$wt"/} (P0+P1=$blocking, AC not covered=$uncovered)"
[[ "$blocking" -eq 0 && "$uncovered" -eq 0 ]]
