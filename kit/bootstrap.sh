#!/usr/bin/env bash
# Copy the review kit into a repository. Never overwrites an existing file.
# Usage: bootstrap.sh <repo-path>
set -euo pipefail
src="$(cd "$(dirname "$0")" && pwd)"
dst="$(cd "${1:?usage: bootstrap.sh <repo-path>}" && git rev-parse --show-toplevel)"
copied=0; kept=0
while IFS= read -r rel; do
  [[ "$rel" == README.md || "$rel" == bootstrap.sh ]] && continue
  if [[ -e "$dst/$rel" ]]; then echo "keep  $rel (exists)"; kept=$((kept + 1)); continue; fi
  mkdir -p "$dst/$(dirname "$rel")"
  cp -p "$src/$rel" "$dst/$rel"; echo "add   $rel"; copied=$((copied + 1))
done < <(cd "$src" && find . -type f ! -path './.review/tmp/*' | sed 's#^\./##' | sort)
chmod +x "$dst"/.review/*.sh 2>/dev/null || true
echo "copied $copied, kept $kept"
cat <<'EOF'

Next:
  1. Edit .review/config.env: test/lint/typecheck commands (JUnit into $REPORT_DIR), TASK_RE, reviewer models.
  2. Edit .review/review-prompt.md: project sentence and severity examples.
  3. Fill .review/risk-tasks.txt and .review/risk-paths.txt.
  4. Edit docs/OPERATIONS.md (roles, local CI, knobs) and REVIEW.md; write docs/PLAN.md with numbered AC
     per task and docs/intent/M1.md (success metric, kill date) with the owner, then
     docs/design/M1.md and docs/design/ui-map.md if there are screens. Set UI_PATHS_RE for your stack.
  5. Commit on main; run the pipeline from a clean checkout at the base:
       VITEST_MAX_WORKERS=1 PROOF_SCOPE=related .review/pipeline.sh M1-T1 /abs/path/to/worktree
EOF
