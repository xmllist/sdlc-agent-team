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
# Artifact checks bind tasks of milestone >= ARTIFACTS_FROM_MILESTONE; earlier tasks get a NOTE.
# Intent, plan and design bind every tier except tier0: a diff wholly inside TIER0_PATHS_RE
# (Markdown by default) needs no metric, plan or design of its own.
if artifacts_bind "$task"; then abad() { bad "$@"; }; else abad() { echo "NOTE (before M$ARTIFACTS_FROM_MILESTONE) $*"; }; fi
full() { [[ "$PREFLIGHT_CHECKS" == all ]]; }

[[ "$wt" != "$DISPATCHER" ]] && ok "worktree is not the dispatcher" || bad "pass the task worktree, not the dispatcher checkout"
[[ -f "$order" ]] && ok "order $ORDERS_DIR/$task.md" || { bad "order not found: $order"; echo "preflight: $fails failed"; exit 1; }
has "^# Order ${task}( |$)" "$(head -1 "$order")" && ok "order title" || bad "first line must be '# Order $task — <title>'"
is_clean "$wt" && ok "worktree clean, HEAD committed" || bad "worktree has uncommitted or untracked files"
full && { is_clean "$DISPATCHER" && ok "dispatcher clean" || bad "dispatcher checkout has local changes (owner files must be committed)"; }

base="$(resolve_base "$wt" "$order" 2>/dev/null)" || base=""
if [[ -n "$base" ]]; then
  ok "base ${base:0:10}"
  git -C "$wt" merge-base --is-ancestor "$base" HEAD && ok "base is an ancestor of HEAD" || bad "base is not an ancestor of HEAD (rebase or set PROOF_BASE)"
  full && { [[ "$(git -C "$DISPATCHER" rev-parse HEAD)" == "$base" ]] && ok "dispatcher HEAD == base" \
    || bad "dispatcher HEAD $(git -C "$DISPATCHER" rev-parse --short HEAD) != base ${base:0:7}; detach the dispatcher at the base so checker and gate are the base's copies"; }
  diff="$(git -C "$wt" diff --name-only "$base"...HEAD)"
  [[ -n "$diff" ]] && ok "diff has $(wc -l <<<"$diff" | tr -d ' ') files" || bad "empty diff against base"
  if full && command -v npx >/dev/null && [[ -f "$wt/commitlint.config.js" || -f "$wt/commitlint.config.mjs" || -f "$wt/.commitlintrc.json" ]]; then
    (cd "$wt" && npx --no-install commitlint --from "$base" --to HEAD >/dev/null 2>&1) && ok "commit subjects pass commitlint" || bad "commitlint rejects a commit subject (scope with stage suffix?)"
  fi
  lines="$(diff_lines "$wt" "$base")"
  if [[ "$lines" -le "$MAX_DIFF_LINES" ]]; then ok "diff size $lines lines (cap $MAX_DIFF_LINES, tests excluded)"
  elif grep -qE '^Large diff: .*owner' "$order"; then ok "diff size $lines lines, owner-approved large diff"
  else abad "diff is $lines lines (cap $MAX_DIFF_LINES, tests excluded); split the task or add 'Large diff: <reason> (owner <date>)' to the order"
  fi
  tier="$(risk_kind "$task" "$wt" "$base")"; echo "INFO tier: $tier"
  [[ -f "$TMP_DIR/oracle-${task}.txt" ]] && ok "test oracle locked" || echo "NOTE test oracle not locked (.review/oracle.sh lock $task <worktree>)"
  if [[ -f "$TMP_DIR/oracle-${task}.txt" ]]; then
    oc="$(sed -nE 's/^commit ([^ ]+).*/\1/p' "$TMP_DIR/oracle-${task}.txt" | head -1)"
    while IFS= read -r f; do
      [[ -z "$f" ]] && continue
      a="$(git -C "$wt" rev-parse -q "$oc:$f" 2>/dev/null || echo absent)"; b="$(git -C "$wt" rev-parse -q "HEAD:$f" 2>/dev/null || echo absent)"
      [[ "$a" == "$b" ]] || bad "locked test changed since ${oc:0:7}: $f"
    done < <(sed -nE 's/^file (.+)$/\1/p' "$TMP_DIR/oracle-${task}.txt")
  fi
  if [[ "$tier" != tier0 && "$INTENT_REQUIRED" == 1 ]]; then
    intent="$(sed -nE 's/^Intent: *`?([^` ]+).*/\1/p' "$order" | head -1)"
    if [[ -z "$intent" ]]; then abad "order has no 'Intent: $INTENT_DIR/<Mx>.md' line"
    elif [[ ! -f "$wt/$intent" ]]; then abad "intent not found: $intent"
    elif ! metric="$(sed -nE '/^Success metric:/{s/^Success metric: *//;p;q;}' "$wt/$intent")" || [[ -z "$metric" ]] \
         || grep -qiE '^<|(^|[^A-Za-z])(TBD|TODO|TBA|FIXME|N/?A)([^A-Za-z]|$)|^\?+$' <<<"$metric"; then
      abad "intent $intent needs a filled 'Success metric:' (no placeholder, TBD or TODO)"
    elif ! kill="$(sed -nE '/^Kill date:/{s/^Kill date: *([0-9-]*).*/\1/;p;q;}' "$wt/$intent")" || ! valid_date "$kill"; then
      abad "intent $intent needs 'Kill date: YYYY-MM-DD' with a real calendar date"
    else ok "intent $intent"
    fi
  fi
  if [[ "$tier" != tier0 && "$PLAN_REQUIRED" == 1 ]]; then
    plan="$ORDERS_DIR/$task.plan.md"; plan_at=""; code_at=""; i=0
    git -C "$wt" cat-file -e "$base:$plan" 2>/dev/null && plan_at=0
    while read -r c; do
      [[ -z "$c" ]] && continue; i=$((i + 1))
      names="$(commit_files "$wt" "$c")"
      [[ -z "$plan_at" ]] && grep -qxF -- "$plan" <<<"$names" && plan_at=$i
      code_names="$(grep -vE "$TEST_FILE_RE" <<<"$names" | grep -vE "$TIER0_PATHS_RE" || true)"
      [[ -z "$code_at" && -n "$code_names" ]] && code_at=$i
    done < <(git -C "$wt" rev-list --reverse --first-parent "$base"..HEAD)
    if [[ ! -f "$wt/$plan" ]]; then abad "plan $plan missing (builder commits it before code)"
    elif [[ -z "$plan_at" ]]; then abad "plan $plan exists but no commit in range adds it"
    elif [[ -n "$code_at" && "$plan_at" -ge "$code_at" ]]; then abad "plan committed in commit #$plan_at, code already in commit #$code_at; plan must come first"
    else ok "plan $plan committed before code"
    fi
  fi
  if [[ "$tier" != tier0 && "$DESIGN_REQUIRED" == 1 ]]; then
    design="$(sed -nE 's/^Design: *`?([^` ]+).*/\1/p' "$order" | head -1)"
    if [[ -z "$design" ]]; then abad "order has no 'Design: $DESIGN_DIR/<Mx>.md' line"
    elif [[ ! -f "$wt/$design" ]]; then abad "design not found: $design"
    elif ! grep -qE '^Status: *(draft *$|approved [0-9]{4}-[0-9]{2}-[0-9]{2})' "$wt/$design"; then abad "design $design needs 'Status: draft' or 'Status: approved <date> by <who>'"
    else ok "design $design ($(sed -nE 's/^Status: *([a-z]+).*/\1/p' "$wt/$design" | head -1))"
    fi
  fi
  if [[ -n "${ADR_TRIGGER_RE:-}" ]] && has "$ADR_TRIGGER_RE" "$(grep -vE "$TEST_FILE_RE" <<<"$diff" || true)"; then
    adr_ref="$(sed -nE 's/^ADR: *`?([^` ]+).*/\1/p' "$order" | head -1)"
    if has "^$ADR_DIR/[^_/][^/]*\.md$" "$diff"; then ok "ADR in diff for schema/state-machine change"
    elif [[ -n "$adr_ref" && "$adr_ref" =~ ^$ADR_DIR/[^_/][^/]*\.md$ && -f "$wt/$adr_ref" ]]; then ok "ADR referenced: $adr_ref"
    else abad "diff touches schema/migration/state machine ($ADR_TRIGGER_RE); add $ADR_DIR/<NNNN>-<slug>.md or 'ADR: <existing file>' in the order"
    fi
  fi
  ui="$(ui_files "$wt" "$base")"
  if [[ -n "$ui" ]]; then
    echo "INFO UI task ($(wc -l <<<"$ui" | tr -d ' ') UI files): owner merges"
    rows="$(design_rows "$order")"; ev="$UI_EVIDENCE_DIR/$task"
    if [[ -z "$rows" ]]; then abad "UI diff needs '## Design' rows: - <screen>: <design ref> :: <states> :: <widths>"
    else
      missing=0
      while IFS=$'\t' read -r scr ref states widths; do
        [[ "$scr" == '!BAD' ]] && { abad "malformed Design row (need '- <screen>: <ref> :: <states> :: <widths>'): $ref"; continue; }
        read -ra st_list <<<"${states//,/ }"; read -ra w_list <<<"${widths//,/ }"
        [[ ${#st_list[@]} -gt 0 && ${#w_list[@]} -gt 0 ]] || { abad "Design row $scr lists no state or no width"; continue; }
        grep -qE "^\| *$scr *\|" "$wt/$UI_MAP_FILE" 2>/dev/null || abad "screen $scr not in $UI_MAP_FILE"
        [[ "$ref" == *://* || "$ref" =~ ^[a-z]+: ]] || [[ -e "$wt/$ref" ]] || abad "design ref not found: $ref"
        for st in "${st_list[@]}"; do for w in "${w_list[@]}"; do
          has '\.([Pp][Nn][Gg]|[Jj][Pp][Ee]?[Gg]|[Ww][Ee][Bb][Pp])$' "$(compgen -G "$wt/$ev/$scr-$st-$w.*" || true)" || { missing=$((missing + 1)); [[ $missing -le 5 ]] && abad "evidence missing: $ev/$scr-$st-$w.png"; }
        done; done
      done <<<"$rows"
      [[ $missing -gt 5 ]] && abad "… $((missing - 5)) more evidence images missing"
      [[ $missing -eq 0 ]] && ok "evidence for every screen × state × width"
      [[ -f "$wt/$ev/divergences.md" ]] && ok "divergences listed" || abad "missing $ev/divergences.md (write 'None.' if the build matches)"
      # Every required image must be committed strictly after the last UI change: screenshots committed
      # with (or before) the code they show cannot prove they were taken from it.
      code_last="$(last_touch "$wt" "$base" "$UI_PATHS_RE")"; stale=()
      while IFS=$'\t' read -r scr _ states widths; do
        [[ "$scr" == '!BAD' ]] && continue
        read -ra st_list <<<"${states//,/ }"; read -ra w_list <<<"${widths//,/ }"
        for st in "${st_list[@]}"; do for w in "${w_list[@]}"; do
          f="$(cd "$wt" && compgen -G "$ev/$scr-$st-$w.*" | head -1 || true)"; [[ -z "$f" ]] && continue
          fre="$(sed 's/[][\.*^$+?(){}|/]/\\&/g' <<<"$f")"
          [[ "$(last_touch "$wt" "$base" "^$fre\$")" -gt "$code_last" ]] || stale+=("$f")
        done; done
      done <<<"$rows"
      if [[ ${#stale[@]} -eq 0 ]]; then ok "evidence captured after the last UI change"
      else abad "evidence is not newer than UI commit #$code_last; recapture from HEAD in a later commit: ${stale[*]:0:5}"
      fi
    fi
    if [[ -n "${UI_BANNED_RE:-}" ]]; then
      hits="$(git -C "$wt" diff -U0 "$base"...HEAD -- $ui | grep -E '^\+[^+]' | grep -iE "$UI_BANNED_RE" | head -3 || true)"
      [[ -z "$hits" ]] && ok "no test/demo wording in UI" || abad "test/demo wording in UI: $(tr '\n' ' ' <<<"$hits" | cut -c1-200)"
    fi
  fi
  if has '(^|/)migrations?/' "$diff"; then
    has '^- ' "$(section "$order" "Migration regressions")" && ok "Migration regressions listed" || abad "diff has a migration; order needs '## Migration regressions'"
  fi
else
  bad "base does not resolve (PROOF_BASE, 'Base:' line or $DEFAULT_BASE)"
fi

if full; then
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
  # Same rule as proof-check: every AC needs a row or the owner's "Proof waiver: ACn" on the dispatcher.
  # A row for an AC that is not in the order cannot be waived.
  known="$(numbered_ac "$order" | cut -d: -f1 | sort)"
  mapped="$(section "$order" "AC tests" | sed -nE 's/^- (AC[0-9]+): *[^ ]+ *:: *[^ ].*/\1/p' | sort -u)"
  waived="$(sed -nE 's/^Proof waiver: *(AC[0-9]+)[[:space:]]*$/\1/p' "$DISPATCHER/$REVIEW_DIR/$task-owner.md" 2>/dev/null || true)"
  unmapped="$(comm -23 <(printf '%s\n' "$known") <(printf '%s\n' "$mapped" "$waived" | sort -u) | paste -sd' ' -)"
  unknown="$(comm -13 <(printf '%s\n' "$known") <(printf '%s\n' "$mapped") | paste -sd' ' -)"
  [[ -z "$unmapped" ]] && ok "every AC has an AC tests row" || bad "no '## AC tests' row for: $unmapped"
  [[ -z "$unknown" ]] || bad "'## AC tests' names an AC that is not in the order: $unknown"
else
  ok "tier0 (reversible paths only): AC tests not required"
fi
fi

sha7="$(git -C "$wt" rev-parse --short=7 HEAD)"
compgen -G "$TMP_DIR/proof-${task}-${sha7}.*" >/dev/null && echo "NOTE old outputs for $task@$sha7 will be archived by pipeline.sh" || true

echo "preflight: $([[ $fails -eq 0 ]] && echo pass || echo "$fails failed")"
[[ $fails -eq 0 ]]
