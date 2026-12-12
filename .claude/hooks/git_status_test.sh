#!/usr/bin/env bash
# Self-test for git_status.sh in throwaway repos: bash .claude/hooks/git_status_test.sh
set -u
hook="$(cd "$(dirname "$0")" && pwd)/git_status.sh"
d="$(mktemp -d)"; trap 'rm -rf "$d"' EXIT
fail=0
check() { # label, output, grep pattern that must match (prefix ! = must not match)
  local label="$1" out="$2" pat="$3"
  if [[ "$pat" == '!'* ]]; then
    if grep -Eq "${pat:1}" <<<"$out"; then echo "FAIL $label"; fail=1; else echo "ok   $label"; fi
  elif grep -Eq "$pat" <<<"$out"; then echo "ok   $label"; else echo "FAIL $label"; fail=1; fi
}
run() { CLAUDE_PROJECT_DIR="$1" bash "$hook"; echo "exit=$?"; }

out="$(run "$d/none")"
check "silent outside a git repo (still exit 0)" "$out" '^exit=0$'
check "no output outside a git repo"             "$out" '!git status'

mkdir "$d/r" && cd "$d/r" && git init -q -b main . && git config user.email t@t && git config user.name t
git commit -q --allow-empty -m init
out="$(run "$d/r")"
check "clean tree shows the branch"   "$out" '^## main'
check "clean tree lists no files"     "$out" '!^( M|\?\?|A )'

echo x > a.rb; echo y > b.rb; git add b.rb
out="$(run "$d/r")"
check "untracked file shown" "$out" '^\?\? a.rb'
check "staged file shown"    "$out" '^A  b.rb'

for i in $(seq 1 60); do : > "f$i.txt"; done
out="$(run "$d/r")"
check "long output is capped"         "$out" '\.\.\. and [0-9]+ more lines'
check "exit code stays 0"             "$out" '^exit=0$'
exit $fail
