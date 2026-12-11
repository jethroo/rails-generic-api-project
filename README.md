# rails-generic-api-project

A showcase of how a **Rails 8 API** can be set up for **team work with AI assistance** (Claude Code today,
agentic workflows later) with **security by design**: the AI works inside a container, its rules are
written down and partly enforced by hooks, and the usual quality gates are part of every change.

The app itself is deliberately small. The point is the setup around it.

## Principles

1. **Rules live in the repo.** [`CLAUDE.md`](CLAUDE.md) is the single entry point for the AI *and* for
   humans: stack, commands, definition of done, conventions. If it is not written there, it is not a rule.
2. **Enforce what matters, document the rest.** Things that must never go wrong (editing `schema.rb`,
   committing a key) are blocked by hooks; style and architecture are guidance plus CI.
3. **The AI works in a box.** Claude runs in a devcontainer next to its own Postgres and Redis, with only the
   project folder mounted. Nothing from the host is exposed.
4. **Humans stay in the loop where it is hard to undo.** Every migration is shown and confirmed first;
   commits happen only on request.
5. **The API contract is a product.** Docs are generated from tests, and released endpoints are frozen
   (see [API conventions](docs/api_conventions.md)).

## Stack

Ruby 3.3 · Rails 8.1 (API mode) · PostgreSQL 17 · **Redis** with Sidekiq and the Redis cache store
(deliberately no Solid Queue/Cache/Cable) · RSpec + FactoryBot · OpenAPI via rswag ·
RuboCop, Brakeman, bundler-audit.

## Getting started

Open the folder in a devcontainer-capable editor ("Reopen in Container"). The container starts the
app, Postgres and Redis, installs Ruby, and prepares the test database. Details, rebuild and purge
instructions: [`.devcontainer/README.md`](.devcontainer/README.md).

```bash
bin/install_git_hooks          # once per clone: enables the pre-commit secret check (bin/setup does it too)
bundle exec rspec              # run the specs
bin/ci                         # everything CI runs: specs, swagger freshness, rubocop, bundler-audit, brakeman
```

Inside the devcontainer, start the dev server with the explicit bind address, otherwise it is not reachable
from the host through the forwarded port:

```bash
bin/rails server -e development -b 0.0.0.0
```

API docs are served at `/api-docs` (outside production); the committed spec is `swagger/v1/swagger.yaml`.
When opened via `localhost`/`127.0.0.1`, the served spec points its server at `http://<that host:port>` so
"Try it out" works over plain http; on any other host the committed `https://{defaultHost}` server is kept.
`bin/api_docs` regenerates the spec if stale and starts the server with the right bind address.

## Working with Claude Code

Start `claude` in the container. It reads `CLAUDE.md` automatically. The workflow it is asked to follow:

- explore existing code and conventions first, propose a plan for anything non-trivial and wait for agreement;
- write tests alongside code, then run the full set of gates and report real results;
- update the OpenAPI document and `docs/api_conventions.md` in the same change;
- ask before adding gems, touching CI/devcontainer files, or running anything destructive.

Project commands (skills):

| Command          | What it does |
|------------------|--------------|
| `/session-stash` | Saves the Claude session into the project folder so it survives a devcontainer rebuild |
| `/session-pop`   | Restores it afterwards; then run `claude --continue` |
| `/add-api-endpoint` | Walks through plan, rswag spec first, route, controller, OpenAPI regeneration, conventions and gates (Claude also uses it on its own when you ask for an endpoint) |

## Security by design

| Layer | Mechanism |
|-------|-----------|
| Isolation | Claude and the app run in a container with Postgres and Redis as sidecars; only the workspace is mounted; credentials come from env vars, never from files in the repo |
| Database safety | A hook blocks edits to `db/schema.rb` / `structure.sql`; `db:*` commands require confirmation; migrations must be shown to the user before they run |
| Secrets | Generic `.gitignore` patterns, `bin/check_sensitive_files` (auto-ignores new keys/`.env` files), a git `pre-commit` hook, and a Claude hook that blocks `git add/commit` while a secret is staged |
| Dependencies and code | Brakeman and bundler-audit in CI and locally; Ruby kept on a patched version |
| Contract stability | Operations marked `x-lifecycle: live` are frozen; breaking changes need a new API version (check is specified, implementation pending) |

Honest limits: hooks are guardrails, not a sandbox. The container has outbound network access and holds
the developer's Claude login inside it; `git commit --no-verify` skips the local pre-commit hook. A CI-side
secret scan and network egress limits are possible next steps.

## Repository map

```
CLAUDE.md                 rules for Claude and developers (start here)
docs/api_conventions.md   living API conventions, lifecycle and versioning rules
.claude/                  hooks (db and secrets guards), skills, shared settings
.githooks/                versioned git hooks (pre-commit secret check)
.devcontainer/            containerized dev environment (app, postgres, redis)
bin/                      ci, swagger freshness check, secret check, hook installer
spec/                     RSpec (request specs double as OpenAPI source)
swagger/v1/               generated OpenAPI document (committed)
```

## Status

Scaffold, tooling, guardrails, the `add-api-endpoint` skill and the first (operational) endpoint `GET /health` are in place. Not done yet: first migration/model, authentication,
the oasdiff contract check (`bin/api_contract_check`), and agentic
workflows (for example a review or implementation agent running under the same guardrails).
Open decisions are tracked at the end of `CLAUDE.md` and in `docs/api_conventions.md`.
