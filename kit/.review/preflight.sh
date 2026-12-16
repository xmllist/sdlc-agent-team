#!/usr/bin/env bash
# Read-only checks before spending a pipeline run. Prints OK/FAIL per line.
# Usage: .review/preflight.sh <task> <worktree>    Exit 0 = all OK, 1 = at least one FAIL.
source "$(dirname "$0")/lib.sh"
task="${1:?usage: preflight.sh <task> <worktree>}"; check_task "$task"
wt="$(worktree_of "${2:?worktree}")"
order="$(order_file "$wt" "$task")"
fails=0
tier=""
ok() { echo "OK   $*"; }
bad() { echo "FAIL $*"; fails=$((fails + 1)); }

[[ "$wt" != "$DISPATCHER" ]] && ok "worktree is not the dispatcher" || bad "pass the task worktree, not the dispatcher checkout"
[[ -f "$order" ]] && ok "order $ORDERS_DIR/$task.md" || { bad "order not found: $order"; echo "preflight: $fails failed"; exit 1; }
head -1 "$order" | grep -qE "^# Order ${task}( |$)" && ok "order title" || bad "first line must be '# Order $task — <title>'"
is_clean "$wt" && ok "worktree clean, HEAD committed" || bad "worktree has uncommitted or untracked files"
is_clean "$DISPATCHER" && ok "dispatcher clean" || bad "dispatcher checkout has local changes (owner files must be committed)"

base="$(resolve_base "$wt" "$order" 2>/dev/null)" || base=""
if [[ -n "$base" ]]; then
  ok "base ${base:0:10}"
  git -C "$wt" merge-base --is-ancestor "$base" HEAD && ok "base is an ancestor of HEAD" || bad "base is not an ancestor of HEAD (rebase or set PROOF_BASE)"
  [[ "$(git -C "$DISPATCHER" rev-parse HEAD)" == "$base" ]] && ok "dispatcher HEAD == base" \
    || bad "dispatcher HEAD $(git -C "$DISPATCHER" rev-parse --short HEAD) != base ${base:0:7}; detach the dispatcher at the base so checker and gate are the base's copies"
  diff="$(git -C "$wt" diff --name-only "$base"...HEAD)"
  [[ -n "$diff" ]] && ok "diff has $(wc -l <<<"$diff" | tr -d ' ') files" || bad "empty diff against base"
  if command -v npx >/dev/null && [[ -f "$wt/commitlint.config.js" || -f "$wt/commitlint.config.mjs" || -f "$wt/.commitlintrc.json" ]]; then
    (cd "$wt" && npx --no-install commitlint --from "$base" --to HEAD >/dev/null 2>&1) && ok "commit subjects pass commitlint" || bad "commitlint rejects a commit subject (scope with stage suffix?)"
  fi
  lines="$(diff_lines "$wt" "$base")"
  if [[ "$lines" -le "$MAX_DIFF_LINES" ]]; then ok "diff size $lines lines (cap $MAX_DIFF_LINES, tests excluded)"
  elif grep -qE '^Large diff: .*owner' "$order"; then ok "diff size $lines lines, owner-approved large diff"
  else bad "diff is $lines lines (cap $MAX_DIFF_LINES, tests excluded); split the task or add 'Large diff: <reason> (owner <date>)' to the order"
  fi
  tier="$(risk_kind "$task" "$wt" "$base")"; echo "INFO tier: $tier"
  [[ -f "$TMP_DIR/oracle-${task}.txt" ]] && ok "test oracle locked" || echo "NOTE test oracle not locked (.review/oracle.sh lock $task <worktree>)"
  if [[ "$tier" != tier0 && "$INTENT_REQUIRED" == 1 ]]; then
    intent="$(sed -nE 's/^Intent: *`?([^` ]+).*/\1/p' "$order" | head -1)"
    if [[ -z "$intent" ]]; then bad "order has no 'Intent: $INTENT_DIR/<Mx>.md' line"
    elif [[ ! -f "$wt/$intent" ]]; then bad "intent not found: $intent"
    elif ! grep -qE '^Success metric: *[^< ]' "$wt/$intent" || ! grep -qE '^Kill date: *[0-9]{4}-[0-9]{2}-[0-9]{2}' "$wt/$intent"; then
      bad "intent $intent needs a filled 'Success metric:' and 'Kill date: YYYY-MM-DD'"
    else ok "intent $intent"
    fi
  fi
  if [[ "$tier" != tier0 && "$PLAN_REQUIRED" == 1 ]]; then
    plan="$ORDERS_DIR/$task.plan.md"; plan_at=""; code_at=""; i=0
    git -C "$wt" cat-file -e "$base:$plan" 2>/dev/null && plan_at=0
    while read -r c; do
      [[ -z "$c" ]] && continue; i=$((i + 1))
      names="$(git -C "$wt" diff-tree --no-commit-id --name-only -r "$c")"
      [[ -z "$plan_at" ]] && grep -qxF "$plan" <<<"$names" && plan_at=$i
      if [[ -z "$code_at" ]] && grep -vE "$TEST_FILE_RE" <<<"$names" | grep -vqE "$TIER0_PATHS_RE"; then code_at=$i; fi
    done < <(git -C "$wt" rev-list --reverse --no-merges "$base"..HEAD)
    if [[ ! -f "$wt/$plan" ]]; then bad "plan $plan missing (builder commits it before code)"
    elif [[ -z "$plan_at" ]]; then bad "plan $plan exists but no commit in range adds it"
    elif [[ -n "$code_at" && "$plan_at" -ge "$code_at" ]]; then bad "plan committed in commit #$plan_at, code already in commit #$code_at; plan must come first"
    else ok "plan $plan committed before code"
    fi
  fi
  if grep -qE '(^|/)migrations?/' <<<"$diff"; then
    section "$order" "Migration regressions" | grep -qE '^- ' && ok "Migration regressions listed" || bad "diff has a migration; order needs '## Migration regressions'"
  fi
else
  bad "base does not resolve (PROOF_BASE, 'Base:' line or $DEFAULT_BASE)"
fi

ac_n="$(numbered_ac "$order" | wc -l | tr -d ' ')"
[[ "$ac_n" -gt 0 ]] && ok "$ac_n AC lines" || bad "order has no '## AC' list"
if [[ "$tier" != tier0 ]]; then
  while IFS= read -r row; do
    [[ -z "$row" ]] && continue
    file="$(sed -E 's/^- AC[0-9]+: *([^ ]+) *::.*/\1/' <<<"$row")"
    name="$(sed -E 's/^.*:: *//' <<<"$row")"
    if [[ ! -f "$wt/$file" ]]; then bad "AC test file missing: $file"
    elif ! grep -qF -- "$name" "$wt/$file"; then bad "AC test name not found in $file: $name"
    fi
  done < <(section "$order" "AC tests" | grep -E '^- AC[0-9]+:')
  section "$order" "AC tests" | grep -qE '^- AC[0-9]+:' && ok "AC tests rows present" || bad "order has no '## AC tests' rows"
else
  ok "tier0 (reversible paths only): AC tests not required"
fi

sha7="$(git -C "$wt" rev-parse --short=7 HEAD)"
compgen -G "$TMP_DIR/proof-${task}-${sha7}.*" >/dev/null && echo "NOTE old outputs for $task@$sha7 will be archived by pipeline.sh" || true

echo "preflight: $([[ $fails -eq 0 ]] && echo pass || echo "$fails failed")"
[[ $fails -eq 0 ]]
