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

is_clean() {
  local changes
  changes="$(git -C "$1" status --porcelain --untracked-files=all)" && [[ -z "$changes" ]]
}

# numbered_ac <order>: AC lines of the order, numbered AC1..ACn (order copies them verbatim from PLAN).
numbered_ac() {
  section "$1" AC | grep -E '^- ' | sed -E 's/^- (AC[0-9]+: *)?//' | awk '{ printf "AC%d: %s\n", NR, $0 }'
}

# valid_coverage <order>: 0 when the verdict on stdin rates every AC of the order, and no other number,
# with a known status and evidence. A reviewer that omits an AC has not reviewed the task. One AC may
# have several entries: the gate needs every one of them covered, so a repeat cannot hide a gap.
valid_coverage() {
  jq -e --argjson n "$(numbered_ac "$1" | wc -l)" '
    $n > 0 and (.ac_coverage | type == "array") and
    all(.ac_coverage[]; (.ac | type == "string" and test("^AC[1-9][0-9]*:")) and
      (.status | IN("covered", "partial", "missing")) and (.evidence | type == "string" and test("\\S"))) and
    ([.ac_coverage[].ac | capture("^AC(?<n>[0-9]+)").n | tonumber] | unique) == [range(1; $n + 1)]
  ' >/dev/null 2>&1
}

# risk_kind <task> <worktree> <base-sha> -> tier0 | normal | risk
#   risk   (tier 2, one-way doors): listed in risk-tasks.txt or the diff touches risk-paths.txt
#   tier0  (reversible): every changed path matches TIER0_PATHS_RE
#   normal (tier 1): everything else
risk_kind() {
  local task="$1" wt="$2" base="$3" pat files
  grep -qE "^${task}([[:space:]]|$)" "$DISPATCHER/${RISK_TASKS_FILE:-.review/risk-tasks.txt}" 2>/dev/null && { echo risk; return; }
  files="$(git -C "$wt" diff --no-renames --name-only "$base"...HEAD)" || die "cannot read diff"
  pat="$({ grep -vE '^[[:space:]]*(#|$)' "$DISPATCHER/${RISK_PATHS_FILE:-.review/risk-paths.txt}" 2>/dev/null || true; } | paste -sd'|' -)"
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

# design_rows <order>: "screen<TAB>ref<TAB>states<TAB>widths" per "## Design" row;
# a malformed row (wrong field count, empty states/widths, ref with spaces) prints "!BAD<TAB><row>".
design_rows() {
  section "$1" Design | awk '
    function trim(x) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", x); return x }
    /^- *[A-Za-z0-9_.-]+:/ {
      line = $0; sub(/^- */, "", line); scr = line; sub(/:.*/, "", scr); sub(/^[^:]*:/, "", line)
      n = split(line, f, "::"); ref = trim(f[1]); st = trim(f[2]); w = trim(f[3])
      if (ref ~ /^<.*>$/) next                                   # template placeholder row
      if (n != 3 || ref == "" || ref ~ /[[:space:]<>]/ || st == "" || w == "") { print "!BAD\t" $0; next }
      print scr "\t" ref "\t" st "\t" w
    }'
}

# commit_files <worktree> <commit>: paths a commit changes against its first parent (merges included).
# (diff-tree -m lists the diff against every parent, so a merge would also show the side branch's files.)
commit_files() { git -C "$1" diff --name-only "$2^1" "$2" 2>/dev/null || git -C "$1" diff-tree --root --no-commit-id --name-only -r "$2"; }

# has <regex> <text>: grep -qE on a here-string. Never pipe into grep -q under pipefail: grep -q exits
# at the first match, the writer gets SIGPIPE and the pipeline reports failure on a match.
has() { grep -qE -- "$1" <<<"$2"; }

# last_touch <worktree> <base> <regex>: 1-based position (oldest first, first-parent line, merges
# included) of the last commit in base..HEAD that changes a path matching regex; 0 when none.
last_touch() {
  local i=0 at=0 c
  while read -r c; do
    [[ -z "$c" ]] && continue; i=$((i + 1))
    has "$3" "$(commit_files "$1" "$c")" && at=$i
  done < <(git -C "$1" rev-list --reverse --first-parent "$2"..HEAD)
  echo "$at"
}

# artifacts_bind <task>: 0 when artifact checks bind this task (milestone >= ARTIFACTS_FROM_MILESTONE).
artifacts_bind() {
  local m; m="$(sed -nE 's/^M([0-9]+)-.*/\1/p' <<<"$1")"
  [[ -z "$m" || "$m" -ge "${ARTIFACTS_FROM_MILESTONE:-0}" ]]
}

# valid_date <YYYY-MM-DD>: 0 when it is a real calendar date (BSD and GNU date).
valid_date() {
  [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
  [[ "$(date -j -f %F "$1" +%F 2>/dev/null || date -d "$1" +%F 2>/dev/null)" == "$1" ]]
}
