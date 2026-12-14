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
RuboCop, Brakeman, bundler-audit, SimpleCov (coverage floor).

## Getting started

Open the folder in a devcontainer-capable editor ("Reopen in Container"). The container starts the
app, Postgres and Redis, installs Ruby, and prepares the test database. Details, rebuild and purge
instructions: [`.devcontainer/README.md`](.devcontainer/README.md).

```bash
bin/install_git_hooks          # once per clone: enables the pre-commit secret check (bin/setup does it too)
bundle exec rspec              # run the specs; also enforces the coverage floor (report: coverage/index.html)
bin/ci                         # everything CI runs: specs, swagger freshness, rubocop, bundler-audit, brakeman
```

Inside the devcontainer, start the dev server with the explicit bind address, otherwise it is not reachable
from the host through the forwarded port:

```bash
bin/rails server -e development -b 0.0.0.0
```

### API docs (Swagger UI)

Once the server is running (`bin/api_docs`, or the `bin/rails server` command above; the devcontainer publishes port 3000
on `127.0.0.1`), the docs are here:

| What | URL |
|------|-----|
| Swagger UI | <http://localhost:3000/api-docs/index.html> |
| Raw OpenAPI document | <http://localhost:3000/api-docs/v1/swagger.yaml> |

- They are served **outside production only**. The document behind them is the committed `swagger/v1/swagger.yaml`,
  generated from the request specs with `bundle exec rake rswag:specs:swaggerize` and never edited by hand.
  `bin/api_docs` regenerates it when it is stale and then starts the server; `bin/check_swagger_current` fails when it is stale.
- "Try it out" works over plain http: when the docs are opened via `localhost`/`127.0.0.1`, the served spec points its
  server at `http://<that host:port>`; on any other host the committed `https://{defaultHost}` server is kept.
- Everything except the unauthenticated operational endpoint (`GET /health`) needs a bearer token. Create a service client
  and issue a key, then click **Authorize** in Swagger UI and paste the token (without `Bearer `):

  ```bash
  NAME=demo SCOPES=payments:read,payments:write bin/rails api_clients:create
  CLIENT=demo bin/rails api_keys:issue      # the token is shown once
  ```

## Working with Claude Code

Start `claude` in the container. It reads `CLAUDE.md` automatically. The workflow it is asked to follow:

- explore existing code and conventions first, propose a plan for anything non-trivial and wait for agreement;
- write tests alongside code, then run the full set of gates and report real results;
- update the OpenAPI document and `docs/api_conventions.md` in the same change;
- ask before adding gems, touching CI/devcontainer files, or running anything destructive;
- check the live git state before talking about commits or branches (a hook prints `git status` on every prompt);
- run the routine quality gates through a read-only `quality-gates` subagent on Haiku (a trial, see `CLAUDE.md`).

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
CLAUDE.md                  rules for Claude and developers (start here)
docs/
  api_conventions.md       living API conventions: auth, errors, idempotency, rate limiting, lifecycle, versioning
  testing.md               test decisions: coverage floor, cache and rate limits in tests
app/
  controllers/             api/v1/ (versioned endpoints), health_controller (operational),
                           concerns/ (authentication, rate limiting, error rendering, pagination)
  models/                  ApiClient, ApiKey, Payment, PaymentLog
  policies/                Pundit policies, deny by default (scope checks and ownership)
  serializers/             explicit JSON representations (no `render json: record`)
  services/                plain Ruby objects with one public `call`: api_keys/, payments/,
                           payment_providers/ (mock), health_check
config/                    routes, initializers (Sidekiq, rswag), environment settings (Redis cache store)
db/                        migrations and the generated schema.rb (never edited by hand)
lib/tasks/                 backend-only credential management (api_clients:*, api_keys:*)
spec/                      RSpec: requests/ (double as OpenAPI source), models/, policies/, services/,
                           factories/, support/
swagger/v1/                generated OpenAPI document (committed)
bin/                       ci, api_docs, swagger freshness check, secret check, hook installer, setup
.simplecov                 coverage configuration and the committed coverage floor
.claude/                   agents (quality-gates), hooks (db, secrets, git status; each with a self-test),
                           skills, scripts, shared settings
.githooks/                 versioned git hooks (pre-commit secret check)
.github/                   CI workflow and Dependabot
.devcontainer/             containerized dev environment (app, postgres, redis)
```

## Status

In place:
- **Setup and guardrails:** devcontainer, hooks, CI, quality gates with a committed coverage floor, the
  `add-api-endpoint` skill, and a `quality-gates` subagent (Haiku) that is being trialled.
- **Authentication and authorization:** services authenticate with revocable API keys (managed by rake tasks), Pundit
  policies deny by default and check scopes and ownership.
- **Endpoints (all documented operations are `draft`):** `GET /up` and `GET /health` (operational; `/health` is rate limited and cached for 5 seconds),
  `GET /api/v1/me`, and payments against a mock provider: `POST /api/v1/payments` (idempotent per client and
  `Idempotency-Key`, keys valid for 24 hours), `GET /api/v1/payments`, `GET /api/v1/payments/:id` and
  `GET /api/v1/payments/:payment_id/logs`. Every client sees only its own payments and logs.
- **Rate limiting:** three tiers (public per IP, authenticated per client, failed authentications per IP), see
  [API conventions](docs/api_conventions.md).

Not done yet: the oasdiff contract check (`bin/api_contract_check`), exposing the API docs in production, and agentic
workflows (for example a review or implementation agent running under the same guardrails).
Open decisions (filtering and sorting of list endpoints, external skills and plugins, which model for which task, an
OAuth2 token endpoint) are tracked at the end of `CLAUDE.md` and in `docs/api_conventions.md`.
