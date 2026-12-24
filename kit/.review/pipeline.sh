#!/usr/bin/env bash
# One command from preflight to gate, so the coordinator spends one turn starting it and one
# reading the summary. Run it in the background from the dispatcher checkout, detached at the base.
#   0. archive old outputs for <task>@<sha7>   1. preflight   2. run-proof (+ proof-check)
#   3. reviewers in parallel (codex; + claude for risk tasks)   4. gate   5. commit records
# Usage: .review/pipeline.sh <task> <worktree>
# Env: PROOF_BASE (base other than main), PIPELINE_COMMIT=0 (do not commit records),
#      SKIP_PREFLIGHT=1 (only when you know why), VITEST_MAX_WORKERS (default 1).
# Exit 0 = pass, 1 = blocked, 2 = could not run.
# Node uses the same monotonic clock across processes on Linux and macOS.
now_ms() { node -p 'Number(process.hrtime.bigint() / 1000000n)'; }
started="$(now_ms)" || exit 2
status_budget_ms=30000
deadline=$((started + status_budget_ms))
# lib.sh resolves the dispatcher with Git before the route is known. Give Git and
# its helpers one absolute deadline, then restore ordinary Git on other routes.
script_dir="$(cd "$(dirname "$0")" && pwd)" || exit 2
watchdog=(node "$script_dir/bounded.mjs" "--deadline=$deadline")
git() {
  local rc=0
  "${watchdog[@]}" git "$@" || rc=$?
  if [[ $rc == 124 ]]; then return 2; fi
  return "$rc"
}
source "$script_dir/lib.sh"
if [[ -z "${STATUS_REPO:-}" ]]; then unset -f git; fi
phase="$started"
task="${1:?usage: pipeline.sh <task> <worktree>}"; check_task "$task"
wt="$(worktree_of "${2:?worktree}")"
export VITEST_MAX_WORKERS="${VITEST_MAX_WORKERS:-1}"
head="$(git -C "$wt" rev-parse HEAD)"; sha7="${head:0:7}"
summary="$TMP_DIR/pipeline-${task}-${sha7}.txt"
say() { printf '%s\n' "$*" | tee -a "$summary"; }
timing() {
  local end
  end="$(now_ms)"
  say "timing: ${1}_ms=$((end - phase)) total_ms=$((end - started))"
  phase="$end"
}

# 0. Never fail on, and never silently delete, outputs of an earlier run on the same HEAD.
if compgen -G "$TMP_DIR/proof-${task}-${sha7}.*" >/dev/null || [[ -f "$summary" ]]; then
  arch="$TMP_DIR/archive/$(date +%Y%m%d-%H%M%S)"; mkdir -p "$arch"
  mv "$TMP_DIR/proof-${task}-${sha7}".* "$summary" "$arch/" 2>/dev/null || true
fi
: >"$summary"
say "pipeline $task @ $sha7 ($(date '+%F %H:%M'))"
stage=preflight
trap 'timing "$stage"' EXIT

# 1. Bound preflight for a proposed merge update. Progress edits keep content review.
order="$(order_file "$wt" "$task")"
[[ -f "$order" ]] || die "order not found: $order"
base="$(resolve_base "$wt" "$order")"
kind="$(risk_kind "$task" "$wt" "$base")"
ui="$(ui_files "$wt" "$base")"
status_update=0
preflight=("$KIT_DIR/preflight.sh" "$task" "$wt")
if [[ "$kind" == tier0 && -n "${STATUS_REPO:-}" && -z "$ui" && "$task" =~ ^M[0-9]+-T[0-9]+(-[A-Za-z0-9]+)?$ ]]; then
  paths="$(git -C "$wt" diff --no-renames --name-only "$base" "$head")"
  if [[ "$paths" == docs/STATUS.md ]]; then
    change="$(git -C "$wt" diff --no-textconv --no-ext-diff -U0 "$base" "$head" -- docs/STATUS.md)"
    if has '^\+\| [^|]+ +\| merged +\|' "$change"; then
      status_update=1
      preflight=("${watchdog[@]}" "${preflight[@]}")
    fi
  fi
fi
if [[ "$status_update" == 0 ]]; then unset -f git; fi
if [[ "${SKIP_PREFLIGHT:-0}" != 1 ]]; then
  pf="$("${preflight[@]}" 2>&1)" || { say "$pf"; say "stop: preflight failed"; exit 2; }
fi
[[ "$(git -C "$wt" rev-parse HEAD)" == "$head" ]] || die "candidate changed during preflight"
say "base $base head $head, route $kind${ui:+, UI task (owner merges)}"
timing preflight
stage=proof
critic=0; [[ -n "$ui" && "$DESIGN_CRITIC" == 1 && "$kind" != risk ]] && critic=1

# 2. Proof and proof-check (dispatcher copies).
log=""
if [[ "$kind" == tier0 ]]; then
  whitespace="$(git -C "$wt" diff --check "$base" "$head" 2>&1)" || { say "$whitespace"; exit 1; }
  if [[ "$status_update" == 1 ]]; then
    [[ "${SKIP_PREFLIGHT:-0}" == 0 && "$PREFLIGHT_CHECKS" == all && "${PROOF_SCOPE:-related}" == related ]] ||
      { say "status requires full preflight and related scope"; exit 2; }
    [[ -f "$DISPATCHER/$RISK_TASKS_FILE" && -f "$DISPATCHER/$RISK_PATHS_FILE" ]] ||
      { say "status requires both risk lists"; exit 2; }
    stage=status
    env -u NODE_TEST_CONTEXT -u PROOF_BASE "${watchdog[@]}" node "$KIT_DIR/check-status.mjs" \
      "$task" "$wt" "$base" "$head" "$STATUS_REPO" "$DEFAULT_BASE" "${STATUS_TEST_FILE:-}" "$ORDERS_DIR" \
      2>&1 | tee -a "$summary" || exit 1
    [[ "$(now_ms)" -lt "$deadline" ]] || { say "stop: STATUS exceeded 30s"; exit 1; }
    say "result: pass (status)"
    exit 0
  fi
  say "tier0: diff check passed; one independent content review"
else
pr=0; "$KIT_DIR/run-proof.sh" "$task" "$wt" 2>&1 | tee -a "$summary" || pr=${PIPESTATUS[0]}
check="$TMP_DIR/proof-${task}-${sha7}.check.json"
[[ -f "$check" ]] && jq -r '.violations | group_by(.rule)[] | "  \(.[0].rule) ×\(length): \(.[0].key) \(.[0].detail)"' "$check" | head -8 | tee -a "$summary"
if [[ $pr -ne 0 ]]; then say "stop: proof did not pass (exit $pr); no review run"; exit "$pr"; fi
log="$TMP_DIR/proof-${task}-${sha7}.log"
fi

# 3. Reviewers in parallel.
timing proof
stage=review
case "$kind" in
  tier0) primary=docs-review ;;
  normal) primary=code-review ;;
  risk) primary=risk-review ;;
  *) die "unknown review route" ;;
esac
secondary=second-review
[[ "$critic" == 1 ]] && secondary=ui-review
if [[ "$kind" == risk || "$critic" == 1 ]]; then
  first_model="$("$KIT_DIR/model.sh" "$primary")"
  second_model="$("$KIT_DIR/model.sh" "$secondary")"
  first_vendor="$("$KIT_DIR/model.sh" "$primary" --vendor)"
  second_vendor="$("$KIT_DIR/model.sh" "$secondary" --vendor)"
  [[ "$first_vendor" != "$second_vendor" && "${first_model##*/}" != "${second_model##*/}" ]] ||
    die "reviewers must use independent vendors and models"
fi
before="$(ls "$wt/$REVIEW_DIR" 2>/dev/null | sort || true)"
cx=0; fx=0
"$KIT_DIR/review.sh" codex "$task" "$wt" "$base" "$log" "$primary" >"$TMP_DIR/pipeline-${task}-codex.out" 2>&1 & cpid=$!
if [[ "$kind" == risk || $critic -eq 1 ]]; then
  "$KIT_DIR/review.sh" claude "$task" "$wt" "$base" "$log" "$secondary" >"$TMP_DIR/pipeline-${task}-claude.out" 2>&1 & fpid=$!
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
usage="$(grep -E '^usage: ' "$TMP_DIR/pipeline-${task}-codex.out" || true)"
[[ -n "$usage" ]] && say "primary $usage"
[[ $cx -gt 1 ]] && say "primary could not run: $(tail -1 "$TMP_DIR/pipeline-${task}-codex.out")"
[[ $fx -gt 1 ]] && say "secondary could not run: $(tail -1 "$TMP_DIR/pipeline-${task}-claude.out")"
[[ $cx -gt 1 || $fx -gt 1 ]] && exit 2

# 4. Gate.
timing review
stage=gate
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
