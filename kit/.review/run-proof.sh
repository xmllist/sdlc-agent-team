#!/usr/bin/env bash
# Run the related proof for one task as plain shell, no model in the loop, then proof-check.
# Selection (related scope): changed lint-able files for LINT/FORMAT, TYPECHECK once, and TEST_CMD on
# changed test files + AC test files + every file under "## Migration regressions" / "## Bootstrap
# regressions" / "## Regressions". There is no automatic fallback to the full suite.
# Usage: .review/run-proof.sh <task> <worktree>
# Writes .review/tmp/proof-<task>-<sha7>.{log,scope.json,check.json} and .reports/.
# Exit 0 = proof and proof-check pass; 1 = failed; 2 = could not run (blocked).
source "$(dirname "$0")/lib.sh"
task="${1:?usage: run-proof.sh <task> <worktree>}"; check_task "$task"
wt="$(worktree_of "${2:?worktree}")"
order="$(order_file "$wt" "$task")"
[[ -f "$order" ]] || die "order not found: $order"
is_clean "$wt" || die "worktree has uncommitted or untracked files; proof runs only on a committed HEAD"
head="$(git -C "$wt" rev-parse HEAD)"
base="$(resolve_base "$wt" "$order")"
stem="$TMP_DIR/proof-${task}-${head:0:7}"
log="$stem.log"; scope="$stem.scope.json"
export REPORT_DIR="$stem.reports"
rm -rf "$REPORT_DIR" "$stem.check.json"; mkdir -p "$REPORT_DIR"

changed="$(git -C "$wt" diff --name-only --diff-filter=ACMR "$base"...HEAD)"
lint_files="$(grep -E "$LINT_FILE_RE" <<<"$changed" || true)"
tests="$( {
  grep -E "$TEST_FILE_RE" <<<"$changed" || true
  section "$order" "AC tests" | sed -nE 's/^- AC[0-9]+: *([^ ]+) *::.*/\1/p'
  for h in "Migration regressions" "Bootstrap regressions" "Regressions"; do section "$order" "$h" | sed -nE 's/^- +([^ ]+) *$/\1/p'; done
} | sort -u )"
[[ -n "$tests" ]] || die "related selection found no test files; fix the order, do not widen scope"
missing=0
while IFS= read -r file; do
  if [[ ! -f "$wt/$file" ]]; then
    echo "missing related test: $file" >&2
    missing=1
  fi
done <<<"$tests"
[[ "$missing" == 0 ]] || die "fix the related test list before running proof"

q() { local out=""; while read -r f; do [[ -n "$f" ]] && out+=" $(printf '%q' "$f")"; done; echo "$out"; }
cmds=()
[[ -n "$lint_files" && -n "$LINT_CMD" ]] && cmds+=("$LINT_CMD$(q <<<"$lint_files")")
[[ -n "$lint_files" && -n "$FORMAT_CMD" ]] && cmds+=("$FORMAT_CMD$(q <<<"$lint_files")")
[[ -n "$TYPECHECK_CMD" ]] && cmds+=("$TYPECHECK_CMD")
cmds+=("$TEST_CMD$(q <<<"$tests")")

jq -n --arg base "$base" --arg head "$head" --arg tests "$tests" --args '{scope:"related",base:$base,head:$head,
  tests:($tests|split("\n")|map(select(.!=""))),commands:$ARGS.positional}' "${cmds[@]}" >"$scope"
{
  echo "# Proof $task on $head"
  echo "# Base: $base"
  echo "# Host: $(uname -sm), node $(node --version 2>/dev/null || echo none), VITEST_MAX_WORKERS=${VITEST_MAX_WORKERS:-unset}"
  echo "# Scope: related; tests: $(tr '\n' ' ' <<<"$tests")"
  printf '#   %s\n' "${cmds[@]}"
  echo "# Started: $(date -u +%FT%TZ)"
} >"$log"
rc=0
for c in "${cmds[@]}"; do
  echo "## \$ $c" >>"$log"
  (cd "$wt" && bash -euo pipefail -c "$c") >>"$log" 2>&1 || { rc=1; echo "## exit non-zero" >>"$log"; }
done
echo "# Finished: $(date -u +%FT%TZ), exit $rc" >>"$log"
[[ "$(git -C "$wt" rev-parse HEAD)" == "$head" ]] && is_clean "$wt" || { echo "HEAD or tree changed during proof" >&2; exit 2; }

# The checker is the dispatcher's copy, never the candidate's.
cc=0
export TEST_FILE_RE RUNNER_CONFIG_RE SKIP_RE
node "$KIT_DIR/proof-check.mjs" --task "$task" --worktree "$wt" --order "$order" --base "$base" --head "$head" \
  --acs "$(numbered_ac "$order" | wc -l | tr -d ' ')" --reports "$REPORT_DIR" --oracle "$TMP_DIR/oracle-${task}.txt" --owner "$DISPATCHER/$REVIEW_DIR/$task-owner.md" --out "$stem.check.json" || cc=$?
echo "proof log: $log (exit $rc); check: $stem.check.json (exit $cc)"
[[ $rc -eq 0 && $cc -eq 0 ]] && exit 0
[[ $cc -eq 2 ]] && exit 2
exit 1
