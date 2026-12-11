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

bundle install
# In the development environment these act on both the development and the test database.
bundle exec rails db:create
# schema.rb only exists once the first migration has been run
if [ -f db/schema.rb ]; then bundle exec rails db:schema:load; fi
