# Shared helpers for the review kit. Source from a script in .review/.
# shellcheck shell=bash
set -euo pipefail

KIT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DISPATCHER="$(cd "$KIT_DIR/.." && git rev-parse --show-toplevel)"
# shellcheck source=/dev/null
source "$KIT_DIR/config.env"
TMP_DIR="$KIT_DIR/tmp"
mkdir -p "$TMP_DIR"

die() { echo "$*" >&2; exit 2; }
need() { command -v "$1" >/dev/null || die "$1 not found"; }

check_task() { [[ "$1" =~ $TASK_RE ]] || die "task id '$1' does not match TASK_RE"; }

# worktree_of <path>: absolute git top-level of a worktree.
worktree_of() { (cd "$1" && git rev-parse --show-toplevel); }

order_file() { echo "$1/$ORDERS_DIR/$2.md"; }

# section <file> <heading>: body of "## <heading>" until the next "## ".
section() { awk -v h="## $2" '/^## /{s=($0==h); next} s' "$1"; }

# resolve_base <worktree> <order>: PROOF_BASE, else "Base:" line in the order, else DEFAULT_BASE.
# A branch name prefers origin/<name> so stale local refs never become the base.
resolve_base() {
  local wt="$1" order="$2" b
  b="${PROOF_BASE:-$(sed -nE 's/^Base: *`?([^` ]+).*/\1/p' "$order" | head -1)}"
  b="${b:-$DEFAULT_BASE}"
  git -C "$wt" rev-parse -q --verify "origin/$b^{commit}" >/dev/null && b="origin/$b"
  git -C "$wt" rev-parse -q --verify "$b^{commit}" || die "base '$b' is not a commit"
}

is_clean() { [[ -z "$(git -C "$1" status --porcelain --untracked-files=all)" ]]; }

# numbered_ac <order>: AC lines of the order, numbered AC1..ACn (order copies them verbatim from PLAN).
numbered_ac() {
  section "$1" AC | grep -E '^- ' | sed -E 's/^- (AC[0-9]+: *)?//' | awk '{ printf "AC%d: %s\n", NR, $0 }'
}

# risk_kind <task> <worktree> <base-sha> -> tier0 | normal | risk
#   risk   (tier 2, one-way doors): listed in risk-tasks.txt or the diff touches risk-paths.txt
#   tier0  (reversible): every changed path matches TIER0_PATHS_RE
#   normal (tier 1): everything else
risk_kind() {
  local task="$1" wt="$2" base="$3" pat files
  grep -qE "^${task}([[:space:]]|$)" "$DISPATCHER/${RISK_TASKS_FILE:-.review/risk-tasks.txt}" 2>/dev/null && { echo risk; return; }
  files="$(git -C "$wt" diff --name-only "$base"...HEAD)"
  pat="$(grep -vE '^\s*(#|$)' "$DISPATCHER/${RISK_PATHS_FILE:-.review/risk-paths.txt}" 2>/dev/null | paste -sd'|' -)"
  if [[ -n "$pat" ]] && grep -qE "$pat" <<<"$files"; then echo risk; return; fi
  if [[ -n "${TIER0_PATHS_RE:-}" && -n "$files" ]] && ! grep -vqE "$TIER0_PATHS_RE" <<<"$files"; then echo tier0; return; fi
  echo normal
}

# diff_lines <worktree> <base>: changed lines outside tests and generated files.
diff_lines() {
  git -C "$1" diff --numstat "$2"...HEAD \
    | T="$TEST_FILE_RE" X="$DIFF_SIZE_EXCLUDE_RE" awk '$3 !~ ENVIRON["T"] && $3 !~ ENVIRON["X"] && $1 != "-" { n += $1 + $2 } END { print n + 0 }'
}

# ui_files <worktree> <base>: changed non-test files matching UI_PATHS_RE (empty when UI checks are off).
ui_files() {
  [[ -n "${UI_PATHS_RE:-}" ]] || return 0
  git -C "$1" diff --name-only --diff-filter=ACMR "$2"...HEAD | grep -E "$UI_PATHS_RE" | grep -vE "$TEST_FILE_RE" || true
}

# design_rows <order>: "screen<TAB>ref<TAB>states<TAB>widths" per "## Design" row.
design_rows() {
  section "$1" Design | awk '
    function trim(x) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", x); return x }
    /^- *[A-Za-z0-9_.-]+:/ {
      line = $0; sub(/^- */, "", line); scr = line; sub(/:.*/, "", scr); sub(/^[^:]*:/, "", line)
      n = split(line, f, "::"); if (n != 3) next
      ref = trim(f[1]); if (ref ~ /[[:space:]<>]/ || ref == "") next
      print scr "\t" ref "\t" trim(f[2]) "\t" trim(f[3])
    }'
}

# last_touch <worktree> <base> <regex>: 1-based position (oldest first) of the last commit in base..HEAD
# that changes a path matching regex; 0 when none.
last_touch() {
  local i=0 at=0 c
  while read -r c; do
    [[ -z "$c" ]] && continue; i=$((i + 1))
    git -C "$1" diff-tree --no-commit-id --name-only -r "$c" | grep -qE "$3" && at=$i
  done < <(git -C "$1" rev-list --reverse --no-merges "$2"..HEAD)
  echo "$at"
}

# artifacts_bind <task>: 0 when artifact checks bind this task (milestone >= ARTIFACTS_FROM_MILESTONE).
artifacts_bind() {
  local m; m="$(sed -nE 's/^M([0-9]+)-.*/\1/p' <<<"$1")"
  [[ -z "$m" || "$m" -ge "${ARTIFACTS_FROM_MILESTONE:-0}" ]]
}
