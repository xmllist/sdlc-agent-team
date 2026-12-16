#!/usr/bin/env bash
# One command from preflight to gate, so the coordinator spends one turn starting it and one
# reading the summary. Run it in the background from the dispatcher checkout, detached at the base.
#   0. archive old outputs for <task>@<sha7>   1. preflight   2. run-proof (+ proof-check)
#   3. reviewers in parallel (codex; + claude for risk tasks)   4. gate   5. commit records
# Usage: .review/pipeline.sh <task> <worktree>
# Env: PROOF_BASE (base other than main), PIPELINE_COMMIT=0 (do not commit records),
#      SKIP_PREFLIGHT=1 (only when you know why), VITEST_MAX_WORKERS (default 1).
# Exit 0 = pass, 1 = blocked, 2 = could not run.
source "$(dirname "$0")/lib.sh"
task="${1:?usage: pipeline.sh <task> <worktree>}"; check_task "$task"
wt="$(worktree_of "${2:?worktree}")"
export VITEST_MAX_WORKERS="${VITEST_MAX_WORKERS:-1}"
head="$(git -C "$wt" rev-parse HEAD)"; sha7="${head:0:7}"
summary="$TMP_DIR/pipeline-${task}-${sha7}.txt"
say() { printf '%s\n' "$*" | tee -a "$summary"; }

# 0. Never fail on, and never silently delete, outputs of an earlier run on the same HEAD.
if compgen -G "$TMP_DIR/proof-${task}-${sha7}.*" >/dev/null || [[ -f "$summary" ]]; then
  arch="$TMP_DIR/archive/$(date +%Y%m%d-%H%M%S)"; mkdir -p "$arch"
  mv "$TMP_DIR/proof-${task}-${sha7}".* "$summary" "$arch/" 2>/dev/null || true
fi
: >"$summary"
say "pipeline $task @ $sha7 ($(date '+%F %H:%M'))"

# 1. Preflight.
if [[ "${SKIP_PREFLIGHT:-0}" != 1 ]]; then
  pf="$("$KIT_DIR/preflight.sh" "$task" "$wt" 2>&1)" || { say "$pf"; say "stop: preflight failed"; exit 2; }
fi
order="$(order_file "$wt" "$task")"
base="$(resolve_base "$wt" "$order")"
kind="$(risk_kind "$task" "$wt" "$base")"
ui="$(ui_files "$wt" "$base")"
say "base ${base:0:10}, route $kind${ui:+, UI task (owner merges)}"
critic=0; [[ -n "$ui" && "$DESIGN_CRITIC" == 1 && "$kind" != risk ]] && critic=1

# 2. Proof and proof-check (dispatcher copies). Tier 0 (docs/copy only) has no tests to run.
log=""
if [[ "$kind" == tier0 ]]; then
  say "tier0: no proof (reversible paths only); one model review, coordinator may merge on green CI"
else
pr=0; "$KIT_DIR/run-proof.sh" "$task" "$wt" 2>&1 | tee -a "$summary" || pr=${PIPESTATUS[0]}
check="$TMP_DIR/proof-${task}-${sha7}.check.json"
[[ -f "$check" ]] && jq -r '.violations | group_by(.rule)[] | "  \(.[0].rule) ×\(length): \(.[0].key) \(.[0].detail)"' "$check" | head -8 | tee -a "$summary"
if [[ $pr -ne 0 ]]; then say "stop: proof did not pass (exit $pr); no review run"; exit "$pr"; fi
log="$TMP_DIR/proof-${task}-${sha7}.log"
fi

# 3. Reviewers in parallel.
before="$(ls "$wt/$REVIEW_DIR" 2>/dev/null | sort || true)"
cx=0; fx=0
"$KIT_DIR/review.sh" codex "$task" "$wt" "$base" "$log" >"$TMP_DIR/pipeline-${task}-codex.out" 2>&1 & cpid=$!
if [[ "$kind" == risk || $critic -eq 1 ]]; then
  "$KIT_DIR/review.sh" claude "$task" "$wt" "$base" "$log" >"$TMP_DIR/pipeline-${task}-claude.out" 2>&1 & fpid=$!
  wait "$fpid" || fx=$?
fi
wait "$cpid" || cx=$?
new="$(comm -13 <(printf '%s\n' "$before") <(ls "$wt/$REVIEW_DIR" | sort) | grep -E "^${task}-.*\.json$" || true)"
for name in $new; do
  jq -r --arg f "${name%.json}" '"\($f) [\(.reviewer.model)]: " +
    ([.findings[].severity] | group_by(.) | map("\(.[0])=\(length)") | join(" ") | if . == "" then "no findings" else . end) +
    "; AC " + ([.ac_coverage[].status] | group_by(.) | map("\(.[0])=\(length)") | join(" "))' "$wt/$REVIEW_DIR/$name" | tee -a "$summary"
  jq -r '.findings[] | select(.severity != "nit") | "  [\(.severity)] \(.file):\(.line) \(.title)"' "$wt/$REVIEW_DIR/$name" | tee -a "$summary"
done
[[ $cx -eq 2 ]] && say "codex could not run: $(tail -1 "$TMP_DIR/pipeline-${task}-codex.out")"
[[ $fx -eq 2 ]] && say "claude could not run: $(tail -1 "$TMP_DIR/pipeline-${task}-claude.out")"
[[ $cx -eq 2 || $fx -eq 2 ]] && exit 2

# 4. Gate.
gate=0; "$KIT_DIR/gate.sh" "$task" "$wt" "$kind" | tee -a "$summary" || gate=${PIPESTATUS[0]}

# 5. Commit records only after a pass, so a failed record never narrows the next round's scope.
if [[ $gate -eq 0 && "${PIPELINE_COMMIT:-1}" == 1 && -n "$new" ]]; then
  files=(); for name in $new; do files+=("$REVIEW_DIR/$name" "$REVIEW_DIR/${name%.json}.md"); done
  git -C "$wt" add -- "${files[@]}"
  git -C "$wt" commit -q -m "docs(${task}): record independent review" >/dev/null 2>&1 \
    && say "committed: $(git -C "$wt" log --oneline -1)" || say "commit failed; records are staged in $wt"
fi
[[ $gate -eq 0 ]] && { say "result: pass"; exit 0; }
say "result: blocked"; exit 1
