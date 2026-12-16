#!/usr/bin/env bash
# Lock the test oracle for a task: the red AC tests committed before any implementation.
#   lock   <task> <worktree>  record HEAD and the AC test files (they must be committed; red-ness is
#                             shown by running the proof once before implementation, not here).
#                             Writes the dispatcher record .review/tmp/oracle-<task>.txt (the candidate
#                             cannot change it) and <worktree>/.review/tmp/oracle.txt for the guard hook.
#   unlock <task> <worktree>  remove both (owner-approved test change; record it in <task>-owner.md).
# proof-check then fails with "oracle-changed" if any locked file differs at HEAD, unless the owner file
# has "Proof waiver: <file>".
source "$(dirname "$0")/lib.sh"
action="${1:?usage: oracle.sh lock|unlock <task> <worktree>}"
task="${2:?task}"; check_task "$task"
wt="$(worktree_of "${3:?worktree}")"
record="$TMP_DIR/oracle-${task}.txt"
case "$action" in
  lock)
    is_clean "$wt" || die "commit the red tests first"
    order="$(order_file "$wt" "$task")"
    files="$(section "$order" "AC tests" | sed -nE 's/^- AC[0-9]+: *([^ ]+) *::.*/\1/p' | sort -u)"
    [[ -n "$files" ]] || die "order has no AC tests"
    while read -r f; do git -C "$wt" cat-file -e "HEAD:$f" 2>/dev/null || die "AC test not committed: $f"; done <<<"$files"
    { echo "commit $(git -C "$wt" rev-parse HEAD)"; printf 'file %s\n' $files; } >"$record"
    mkdir -p "$wt/.review/tmp"; printf '%s\n' $files >"$wt/.review/tmp/oracle.txt"
    echo "oracle locked for $task at $(git -C "$wt" rev-parse --short HEAD): $(tr '\n' ' ' <<<"$files")"
    ;;
  unlock) rm -f "$record" "$wt/.review/tmp/oracle.txt"; echo "oracle unlocked for $task" ;;
  *) die "action must be lock or unlock" ;;
esac
