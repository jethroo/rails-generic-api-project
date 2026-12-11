#!/usr/bin/env bash
# PreToolUse hook (see CLAUDE.md "Migrations & schema").
#  - Blocks direct edits of db/schema.rb and db/structure.sql.
#  - Forces a user confirmation before db:* commands that change the database
#    (explicit RAILS_ENV=test is exempt).
set -uo pipefail

input="$(cat)"
tool="$(jq -r '.tool_name // empty' <<<"$input")"

deny() { echo "BLOCKED: $1" >&2; exit 2; }
ask() {
  jq -n --arg r "$1" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"ask",permissionDecisionReason:$r}}'
  exit 0
}

case "$tool" in
  Edit|Write|NotebookEdit)
    path="$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' <<<"$input")"
    if [[ "$path" =~ (^|/)db/(schema\.rb|structure\.sql)$ ]]; then
      deny "db/schema.rb and db/structure.sql are generated. Write a migration, show it to the user, and run it after confirmation."
    fi
    ;;
  Bash)
    cmd="$(jq -r '.tool_input.command // empty' <<<"$input")"
    # Write operation and target must be in the same command segment (no ; & | or newline between),
    # so commands or heredocs that merely mention the file are not blocked.
    seg=$'[^;&|\n]*'
    target='db/(schema\.rb|structure\.sql)'
    if [[ "$cmd" =~ (\>|sed[[:space:]]+-i|tee|[[:space:]]mv|[[:space:]]cp|[[:space:]]rm|git[[:space:]]+(checkout|restore))${seg}${target} ]]; then
      deny "Do not modify db/schema.rb or db/structure.sql directly; it only changes via migrations."
    fi
    if [[ "$cmd" =~ db:(migrate|rollback|redo|reset|drop|setup|prepare|schema:load|structure:load|seed|environment:set|forward|backward) ]] \
       && [[ ! "$cmd" =~ RAILS_ENV=test ]]; then
      ask "Database-changing command. Per CLAUDE.md the migration must have been shown and confirmed first."
    fi
    ;;
esac
exit 0
