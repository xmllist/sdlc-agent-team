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

risk_kind() { # risk_kind <task> <worktree> <base-sha> -> normal|risk
  local task="$1" wt="$2" base="$3" pat
  grep -qE "^${task}([[:space:]]|$)" "$KIT_DIR/risk-tasks.txt" 2>/dev/null && { echo risk; return; }
  pat="$(grep -vE '^\s*(#|$)' "$KIT_DIR/risk-paths.txt" 2>/dev/null | paste -sd'|' -)"
  if [[ -n "$pat" ]] && git -C "$wt" diff --name-only "$base"...HEAD | grep -qE "$pat"; then echo risk; else echo normal; fi
}
