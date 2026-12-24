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
if [[ "${2:-}" == --vendor ]]; then
  name="$(tr '[:upper:]' '[:lower:]' <<<"${model##*/}")"
  case "$name" in
    claude*|sonnet*|opus*|haiku*|cc-fable*) vendor=anthropic ;;
    gpt-*|o[134]*|codex*) vendor=openai ;;
    glm-*) vendor=zai ;;
    gemini-*) vendor=google ;;
    *)
      key="${key%_MODEL}_VENDOR"
      vendor="$(tr '[:upper:]' '[:lower:]' <<<"${!key:-}")"
      [[ "$vendor" =~ ^[a-z0-9][a-z0-9.-]*$ ]] || { echo "set $key for custom model $model" >&2; exit 2; }
      ;;
  esac
  printf '%s\n' "$vendor"
else
  printf '%s\n' "$model"
fi
