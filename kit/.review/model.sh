#!/usr/bin/env bash
# Resolve step overrides from the trusted checkout for both CLI and agent dispatch.
set -euo pipefail
source "$(dirname "$0")/config.env"
case "${1:-}" in
  plan|design|build|test-author|fix|release|maintain|docs-review|code-review|risk-review)
    fallback="$CODEX_MODEL" ;;
  second-review|ui-review) fallback="$CLAUDE_REVIEW_MODEL" ;;
  *) echo "expected plan, design, build, test-author, fix, release, maintain, docs-review, code-review, risk-review, second-review or ui-review" >&2
     exit 2 ;;
esac
key="$(tr '[:lower:]-' '[:upper:]_' <<<"$1")_MODEL"
model="${!key:-$fallback}"
[[ "$model" =~ ^[a-zA-Z0-9][a-zA-Z0-9._:/@+-]*$ ]] || { echo "invalid $key" >&2; exit 2; }
printf '%s\n' "$model"
