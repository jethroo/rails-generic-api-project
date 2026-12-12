#!/usr/bin/env bash
# UserPromptSubmit hook: puts the live `git status --short --branch` into Claude's context before every prompt, so
# claims about branch, uncommitted files and commits are never based on a stale snapshot. Clean tree = one line.
# Output is capped; outside a git repository it stays silent. Never blocks (always exits 0).
dir="${CLAUDE_PROJECT_DIR:-$PWD}"
out="$(git -C "$dir" status --short --branch 2>/dev/null)" || exit 0
total="$(printf '%s\n' "$out" | wc -l | tr -d ' ')"
echo "git status (live, checked just now):"
printf '%s\n' "$out" | head -n 40
[ "$total" -gt 40 ] && echo "... and $((total - 40)) more lines"
exit 0
