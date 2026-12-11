#!/usr/bin/env bash
# Claude hook (see CLAUDE.md "Sensitive files").
#  PostToolUse (Write|Edit|Bash): add newly appeared untracked sensitive files to .gitignore and tell Claude.
#  PreToolUse  (Bash with git add/commit): same auto-ignore, then block if a sensitive file is tracked/staged.
set -uo pipefail
input="$(cat)"
event="$(jq -r '.hook_event_name // empty' <<<"$input")"
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
[ -x bin/check_sensitive_files ] || exit 0

case "$event" in
  PostToolUse)
    out="$(bin/check_sensitive_files --fix --quiet 2>&1)"; code=$?
    if [ -n "$out" ]; then
      jq -n --arg m "$out"$'\n'"Tell the user about this; do not commit these files." \
        '{hookSpecificOutput:{hookEventName:"PostToolUse",additionalContext:$m}}'
    fi
    exit 0 ;;
  PreToolUse)
    cmd="$(jq -r '.tool_input.command // empty' <<<"$input")"
    [[ "$cmd" =~ git[[:space:]]+(add|commit|stash) ]] || exit 0
    out="$(bin/check_sensitive_files --fix --quiet 2>&1)"; code=$?
    if [ "$code" != 0 ]; then echo "BLOCKED: $out" >&2; exit 2; fi
    exit 0 ;;
esac
exit 0
