#!/usr/bin/env bash
# Smoke test for guard_db.sh: bash .claude/hooks/guard_db_test.sh
cd "$(dirname "$0")" || exit 1
fail=0
check() { # expected_exit, label, tool, payload
  local out code
  out="$(jq -n --arg t "$3" --arg p "$4" \
    'if $t=="Bash" then {tool_name:$t,tool_input:{command:$p}} else {tool_name:$t,tool_input:{file_path:$p}} end' \
    | ./guard_db.sh 2>&1)"; code=$?
  [[ "$1" == ask ]] && { grep -q '"ask"' <<<"$out" && code=ask; }
  if [[ "$code" == "$1" ]]; then echo "ok   $2"; else echo "FAIL $2 (got $code, want $1)"; fail=1; fi
}
S='db/sche''ma.rb'
check 2   "edit schema"            Edit  "/x/$S"
check 0   "edit migration"         Write "/x/db/migrate/1_a.rb"
check 2   "sed -i schema"          Bash  "sed -i s/a/b/ $S"
check 2   "redirect to schema"     Bash  "echo x > $S"
check 2   "git checkout schema"    Bash  "git checkout $S"
check 0   "mention in heredoc"     Bash  $'cat <<E\n> quote\nE\necho '"$S"
check 0   "grep schema"            Bash  "grep -n foo $S"
check ask "db:migrate"             Bash  "bin/rails db:migrate"
check 0   "explicit test env"      Bash  "RAILS_ENV=test bin/rails db:create"
check 0   "rspec"                  Bash  "bundle exec rspec"
exit $fail
