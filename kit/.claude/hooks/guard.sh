#!/usr/bin/env bash
# PreToolUse guard for builder sessions. Exit 2 blocks the tool call and shows the reason to the agent.
#   1. Untouchable test oracle: files listed in .review/tmp/oracle.txt (written by the coordinator
#      after the red tests are committed) cannot be edited or written.
#   2. Secrets: SECRET_PATH_RE files cannot be read, edited or written (SECRET_ALLOW_RE excepted).
#   3. One-way doors: Bash commands matching DENY_CMD_RE are refused.
# Wire in .claude/settings.json (see kit/README.md). Reads the hook JSON on stdin.
set -uo pipefail
root="${CLAUDE_PROJECT_DIR:-$(pwd)}"
# shellcheck source=/dev/null
cfg="$root/.review/config.env"; [[ -f "$cfg" ]] || cfg="$root/.review/kit/config.env"   # kit beside a project's own .review
source "$cfg" 2>/dev/null || exit 0
input="$(cat)"
tool="$(jq -r '.tool_name // ""' <<<"$input")"
path="$(jq -r '.tool_input.file_path // .tool_input.notebook_path // .tool_input.path // ""' <<<"$input")"
cmd="$(jq -r '.tool_input.command // ""' <<<"$input")"
rel="${path#"$root"/}"

block() { echo "BLOCKED by .claude/hooks/guard.sh: $*" >&2; exit 2; }

if [[ -n "$rel" ]]; then
  if [[ "$tool" =~ ^(Edit|Write|MultiEdit|NotebookEdit)$ && -f "$root/.review/tmp/oracle.txt" ]] \
     && grep -qxF -- "$rel" "$root/.review/tmp/oracle.txt"; then
    block "$rel is a locked test oracle for this task. Change the implementation, not the test. If the test is wrong, stop and report it to the coordinator."
  fi
  if grep -qE -- "$SECRET_PATH_RE" <<<"$rel" && ! grep -qE -- "${SECRET_ALLOW_RE:-^$}" <<<"$rel"; then
    block "$rel matches SECRET_PATH_RE; agents never read or write secrets."
  fi
fi
if [[ "$tool" == Bash && -n "$cmd" ]]; then
  grep -qiE -- "$DENY_CMD_RE" <<<"$cmd" && block "command matches DENY_CMD_RE (one-way door); ask the owner."
  if grep -qE -- '(^|[[:space:]/])\.env(\.[A-Za-z0-9_-]+)?([[:space:]]|$)' <<<"$cmd" && ! grep -qE -- '\.env\.example' <<<"$cmd"; then
    block "command touches a .env file; agents never read secrets."
  fi
fi
exit 0
