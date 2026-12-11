#!/usr/bin/env bash
# Self-test for bin/check_sensitive_files in a throwaway repo: bash .claude/hooks/guard_sensitive_test.sh
set -u
src="$(cd "$(dirname "$0")/../.." && pwd)"
d="$(mktemp -d)"; trap 'rm -rf "$d"' EXIT
cd "$d" && git init -q . && mkdir -p bin config && cp "$src/bin/check_sensitive_files" bin/ && : > .gitignore
git config user.email t@t && git config user.name t
fail=0
t() { # label expected_exit command...
  local label="$1" want="$2"; shift 2
  "$@" >/dev/null 2>&1; local got=$?
  if [ "$got" = "$want" ]; then echo "ok   $label"; else echo "FAIL $label (got $got, want $want)"; fail=1; fi
}
echo k > config/master.key; echo x > .env; echo ok > .env.example; echo p > server.pem; echo y > app.rb
t "report finds unignored master.key" 1 bin/check_sensitive_files
t "--fix ignores them, nothing left"  0 bin/check_sensitive_files --fix
t "master.key is now ignored"         0 git check-ignore -q config/master.key
t "app.rb is not ignored"             1 git check-ignore -q app.rb
t ".env.example stays addable"         1 git check-ignore -q .env.example
t "git add . stages no secrets"        0 bash -c 'git add . && ! git diff --cached --name-only | grep -Eq "master.key|^.env$|server.pem"'
t "--staged passes on clean index"     0 bin/check_sensitive_files --staged
git add -f config/master.key
t "--staged blocks forced master.key"  1 bin/check_sensitive_files --staged
exit $fail
