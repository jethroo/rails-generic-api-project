#!/usr/bin/env bash
# Prepares the agent environment so `bundle exec rspec` works out of the box.
# Idempotent: safe to re-run.
set -euo pipefail
cd "$(dirname "$0")/.."

export RBENV_ROOT=/home/node/.rbenv
export PATH="$RBENV_ROOT/bin:$RBENV_ROOT/shims:$PATH"

# The workspace is a virtiofs bind mount whose root dir intermittently reports
# uid 0 after git writes the index, which trips git's "dubious ownership" check
# (and the harness' worktree isolation). Trust the path explicitly.
git config --global --get-all safe.directory | grep -qxF "$PWD" \
  || git config --global --add safe.directory "$PWD"

rbenv install --skip-existing "$(cat .ruby-version)"
rbenv rehash

# config/database.yml is normally rendered from Vault (gitignored). For the
# agent environment write a local, test-only one pointing at the postgres service.
if [ ! -f config/database.yml ]; then
  # Database name derives from the project folder (e.g. foo-project_test).
  PROJECT="$(basename "$PWD" | tr -c 'a-zA-Z0-9\n' '_')"
  cat > config/database.yml <<YML
test:
  adapter: postgresql
  database: ${PROJECT}_test
  encoding: unicode
  host: ${DB_HOST}
  username: ${DB_USERNAME}
  password: ${DB_PASSWORD}
YML
fi

# CI uses an empty test secrets file (also gitignored).
[ -f config/secrets.yml ] || printf 'test:\n' > config/secrets.yml

bundle install
bundle exec rails db:create db:schema:load RAILS_ENV=test

# Feature specs render layouts that need the compiled tailwind.css (gitignored).
bundle exec rails tailwindcss:build RAILS_ENV=test
