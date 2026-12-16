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
  # Secrets: every word of the command (split on quotes, shell operators and ':' as in HEAD:.env)
  # is checked as a path, so cat/less/cp/git show/redirections cannot reach a secret either.
  while IFS= read -r w; do
    [[ -z "$w" ]] && continue; w="${w#"$root"/}"; w="${w#./}"
    if grep -qE -- "$SECRET_PATH_RE" <<<"$w" && ! grep -qE -- "${SECRET_ALLOW_RE:-^$}" <<<"$w"; then
      block "command names $w, which matches SECRET_PATH_RE; agents never read or write secrets."
    fi
  done < <(tr "\"'\`;|&<>()=:[:space:]" '\n' <<<"$cmd")
  # Locked oracle: a command naming a locked test together with any write form is refused.
  # Commands that write without naming the file (globs, 'git checkout .') are caught afterwards by the
  # oracle check in preflight.sh and proof, which compare blobs against the locked commit.
  if [[ -f "$root/.review/tmp/oracle.txt" ]]; then
    write_re='(^|[^A-Za-z])(tee|cp|mv|rm|ln|install|truncate|patch|dd|unlink|shred)([^A-Za-z]|$)|sed[[:space:]]+(-[A-Za-z]*[[:space:]]+)*-[A-Za-z]*i|perl[[:space:]]+-[A-Za-z]*i|(python3?|node|ruby|perl|deno|bun)[[:space:]]+(-[A-Za-z]+[[:space:]]+)*-[ce]([[:space:]]|$)|git[[:space:]]+(checkout|restore|apply|am|mv|rm|stash|reset|cherry-pick|revert|update-index)([^A-Za-z]|$)'
    while IFS= read -r f; do
      [[ -z "$f" ]] && continue
      grep -qF -- "$f" <<<"$cmd" || continue
      fre="$(sed 's/[][\.*^$+?(){}|/]/\\&/g' <<<"$f")"
      if grep -qE -- "$write_re" <<<"$cmd" || grep -qE -- ">>?[[:space:]]*[\"']?[^[:space:]&]*$fre" <<<"$cmd"; then
        block "command may write $f, a locked test oracle. Change the implementation, not the test."
      fi
    done <"$root/.review/tmp/oracle.txt"
  fi
fi
exit 0
