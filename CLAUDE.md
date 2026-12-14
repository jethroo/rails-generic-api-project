# CLAUDE.md

Rails 8 API-only application. This file is the entry point for both Claude and human developers:
it says how we work here. Details live in `docs/` and are linked below. Keep this file short;
if a section grows, move it to `docs/` and link it.

## Stack (decided)

| Concern         | Choice                                                                 |
|-----------------|------------------------------------------------------------------------|
| Ruby / Rails    | Ruby 3.3.x (`.ruby-version`), Rails 8.1, `--api` mode                  |
| Database        | PostgreSQL 17                                                          |
| Jobs / cache    | **Redis** (Sidekiq as ActiveJob adapter, `redis_cache_store`)          |
| Tests           | RSpec (no Minitest), FactoryBot                                        |
| API docs        | OpenAPI 3 via `rswag`, generated from request specs                    |
| Quality gates   | RuboCop (`rubocop-rails-omakase` + `rubocop-rspec`), Brakeman, bundler-audit, SimpleCov (line + branch coverage floor) |

**Do not use the Solid trifecta** (`solid_queue`, `solid_cache`, `solid_cable`). Rails 8 generates
them by default, so remove or skip them whenever scaffolding. Redis is the single backing service
for queues, cache and any pub/sub. Revisit only by explicit team decision, then update this file.

## Environment

Development runs in the devcontainer (`.devcontainer/`): app + `postgres` + `redis` services.
Commands run in the **development** environment by default (`RAILS_ENV` is not set); both a development and a test
database exist. `bundle exec rspec` switches to test by itself; pass `RAILS_ENV=test` explicitly for anything else that must
use the test DB (the `bin/` scripts already do). `db:*` commands against development need confirmation (see "Migrations & schema").
Connection settings come from env vars: `DB_HOST`, `DB_USERNAME`, `DB_PASSWORD`, `REDIS_URL`.
Never hardcode hosts or credentials; read them from ENV (`config/database.yml`, initializers).
Never commit `config/master.key`, `.env*` files or credentials.

## Commands

```bash
bundle exec rspec                         # full suite (must pass before every commit); also checks the coverage floor
bundle exec rspec spec/requests/foo_spec.rb:42   # single example
bundle exec rubocop -A                    # lint + autocorrect (omit -A to only report)
bundle exec brakeman -q --no-pager        # security static analysis
bundle exec bundler-audit check --update  # vulnerable gems
bundle exec rake rswag:specs:swaggerize   # regenerate swagger/v1/swagger.yaml
bin/rails db:migrate                      # then check db/schema.rb diff is only what you intended
bin/ci                                    # rspec, swagger freshness, rubocop, bundler-audit, brakeman
bin/check_swagger_current                 # fails if swagger.yaml is stale
bin/api_docs                              # regenerate swagger if stale, serve app; UI at :3000/api-docs/index.html
NAME=svc SCOPES=a:read bin/rails api_clients:create   # service credentials: also api_keys:issue|list|revoke, api_clients:disable
```

## Definition of done (every change, no exceptions)

1. Tests written **first or alongside**; `bundle exec rspec` green, coverage at or above the committed floor
   (`.simplecov`, see `docs/testing.md`; raise it when coverage grows, never lower it silently).
2. `bundle exec rubocop` clean. Fix offenses; never add `rubocop:disable` or edit `.rubocop.yml`
   to silence something without saying why in the PR.
3. `bundle exec brakeman` shows no new warnings. Do not blindly ignore; if a warning is a false
   positive, add it to `config/brakeman.ignore` with a written note.
4. **OpenAPI is updated in the same change** for any endpoint, parameter, response or error shape
   that changed: the rswag request spec is the source, then run `rswag:specs:swaggerize` and commit
   the regenerated `swagger/v1/swagger.yaml`. A PR that changes API behaviour without a doc diff is
   incomplete.
5. **Live contracts are frozen.** Never make a breaking change to an operation marked
   `x-lifecycle: live`; add a new version instead (see "Lifecycle & contract stability" in
   `docs/api_conventions.md`). CI runs an oasdiff check against main; do not work around it.
6. If the change introduces or alters a convention (naming, error format, pagination, auth,
   versioning...), record it in `docs/api_conventions.md` in the same change.
7. Database changes follow the "Migrations & schema" rules below.

## Architecture & code conventions

- **Every client-facing endpoint is versioned.** Routes live under `/api/v<N>/...`. Only operational endpoints (`/up`, `/health`) are unversioned, see conventions. Controllers in `app/controllers/api/v1/`.
- **Every endpoint requires authentication unless explicitly stated otherwise** (secure by default, see
  "Authentication & authorization" in `docs/api_conventions.md`). Public endpoints are exceptions: ask first, opt out explicitly
  (`skip_before_action :authenticate!`, `security: []` in the spec), call `public_rate_limit` in the controller
  (`authentication_guard_spec` fails for a public route without it) and list them in `RouteInventory::PUBLIC_API_PATHS`.
- Resources created by a client belong to that `ApiClient`: load them through `policy_scope`, so another client's record is a 404
  (see "Client-owned resources" in `docs/api_conventions.md`).
- Every action calls `authorize` (Pundit, deny by default; `verify_authorized` fails loudly if forgotten).
- Controllers stay thin: authenticate, authorize, parse params, call a model/service, render.
  Business logic goes in models or `app/services/` (plain Ruby objects, one public `call`).
- Serialization is explicit (no `render json: record`), see `docs/api_conventions.md`.
- Strong params in every write action. Never `permit!`.
- Background work: `ApplicationJob` subclasses, idempotent, args are IDs/primitives, never AR objects.
- Add DB constraints (null, unique, foreign keys) and indexes, not just model validations.
- Prefer Rails built-ins over new gems. Adding a gem needs a one-line justification in the PR.
- Follow RuboCop; do not argue style in this file.

## Migrations & schema

- **Never edit `db/schema.rb` by hand** (or `db/structure.sql`). It is generated only by running
  migrations (`bin/rails db:migrate`). If it looks wrong, fix the migration, rollback and re-run.
- **Every migration must be shown to the user and explicitly confirmed before it is run.** Write the
  migration file, show its full content (plus the SQL impact: locks, backfills, table size concerns),
  and wait for a go-ahead. Never run `db:migrate`, `db:rollback`, `db:reset`, `db:schema:load`
  or `db:drop` against anything but the test DB without confirmation. Confirmation for one migration
  does not cover the next.
- Enforced by a hook (`.claude/hooks/guard_db.sh`, registered in `.claude/settings.json`): edits to
  `db/schema.rb` / `structure.sql` are blocked, and `db:*` commands prompt for confirmation
  (explicit `RAILS_ENV=test` is exempt). Do not try to bypass it.
- Migrations must be reversible (`change` with reversible ops, or explicit `up`/`down`).
- After migrating, review the `db/schema.rb` diff and report that it contains only the intended change.
- Never edit a migration that has already been merged to main; add a new one.

## Sensitive files

Keys, `.env*`, `config/secrets.yml` and local settings must never reach git. Layers:
- `.gitignore` has generic patterns (`*.key`, `*.pem`, `.env.*`, ...), so `git add .` skips them.
- `bin/check_sensitive_files [--fix]` finds sensitive files that are untracked-but-not-ignored (`--fix` appends
  them to `.gitignore`) or already tracked/staged. Extend its `sensitive` regex when a new kind of secret appears.
- Git `pre-commit` hook (`.githooks/`, enabled by `bin/install_git_hooks` / `bin/setup`) blocks commits that stage them.
  Hooks are per clone: run `bin/install_git_hooks` after cloning.
- Claude hook (`.claude/hooks/guard_sensitive.sh`): after tool use it auto-ignores new sensitive files and tells you;
  it blocks `git add/commit/stash` while a sensitive file is tracked or staged. If it fires, tell the user, never
  force-add (`git add -f`) and never bypass with `--no-verify`.
- If a secret was ever committed or pushed: stop, tell the user, it must be rotated (removing it from history is not enough).

## Testing conventions (RSpec)

- Primary test type is the **request spec** in `spec/requests/api/v1/`; these double as the OpenAPI source.
- Unit specs for models, services and jobs; no controller specs, no view specs.
- Factories in `spec/factories/` (FactoryBot); no fixtures. Keep factories minimal and valid.
- Test behaviour (status, body, side effects), not implementation. Cover the unhappy paths:
  401/403/404/422 and validation errors, not only 2xx.
- No real network calls; stub with WebMock. Tests must not depend on order or on seed data.
- Test-specific decisions (coverage floor, cache/rate-limit handling in tests): **[docs/testing.md](docs/testing.md)**.

## API conventions

Authoritative and growing: **[docs/api_conventions.md](docs/api_conventions.md)**. Read it before
adding or changing an endpoint, and follow it exactly. If something is not covered yet, pick the
simplest consistent option, state it in your response, and add it to that document.

## Working with Claude (AI workflow)

- Explore before editing: read neighbouring controllers/specs and `docs/api_conventions.md` first,
  and match existing patterns.
- For anything beyond a small fix, propose the plan (endpoints, schema, migrations) and wait for
  agreement before writing code.
- Keep diffs focused: no drive-by refactors, no unrelated formatting changes.
- Run the full "definition of done" checks yourself and report the actual result; if something
  fails or you skipped it, say so.
- Ask before: any migration (always), adding a gem, changing the DB engine/queue/cache choice, editing CI or devcontainer
  files, running destructive DB or git commands, or anything touching credentials.
- **Check git state first.** Before saying anything about what is committed, uncommitted, pushed or on which branch, before
  proposing a commit or PR, and before starting work that edits files, look at the live `git status --short --branch`
  (a `UserPromptSubmit` hook, `.claude/hooks/git_status.sh`, prints it every turn; re-run it yourself after you or the
  user may have committed). Never repeat an earlier "nothing is committed" without checking: the user commits in between.
- **Quality gates run through the `quality-gates` subagent (Haiku)** (`.claude/agents/quality-gates.md`): for the routine
  "are rspec, rubocop, brakeman, bundler-audit and swagger green?" run, spawn it (`Agent` with `subagent_type:
  "quality-gates"`, or `model: "haiku"` on a general agent if it is not loaded yet). It only reports. Treat a PASS as
  true only if its report quotes the numbers; on any FAIL, or if its report is vague, re-run the gate yourself and debug
  with the raw output. Do not delegate debugging or fixing. (Trial, see the model open decision below.)
- Commits: small, imperative subject, one logical change each. Do not commit unless asked.
- Adding or changing an endpoint: use the `add-api-endpoint` skill (`.claude/skills/add-api-endpoint/`). It walks through
  plan, rswag spec first, controller, OpenAPI, conventions and gates.

## Known issues / TODO

- `db/schema.rb` exists and is committed; it is generated by migrations only (see "Migrations & schema").
- `bin/api_contract_check` (oasdiff, see `docs/api_conventions.md`) is not implemented yet.
- Open decisions: filtering and sorting of list endpoints (see conventions doc). Serializers, pagination and error format are decided.
- Auth: services authenticate with revocable API keys, authorization via Pundit (see conventions). An OAuth2
  client-credentials token endpoint may be added later alongside keys; not decided yet.
- Swagger UI/spec is mounted at `/api-docs` outside production only. Production exposure is undecided.
- Session continuity across devcontainer rebuilds: `/session-stash [name]` before, `/session-pop` after, then
  `claude --continue` (stored in gitignored `tmp/claude-session-stash/`, login not included).
- Open decision: external/third-party skills (and plugins/MCP servers). Whether to allow them at all, and how to vet them
  first (scan for prompt injection/phishing, downloads, `curl | sh`, code execution, credential access; pin versions,
  review before enabling). Until decided, do not install external skills.
- Open decision, in trial (started 2026-12-12): which Claude model (and effort) for which task. Trial so far: routine
  quality gates run on Haiku via the `quality-gates` subagent. Idea for the rest: default model for implementation, the
  strongest model with high effort for design, migrations, security-relevant code and reviews. To decide after a few real
  runs: did Haiku's reports stay faithful (no false PASS, verbatim failures), what did it save, and where else it applies
  (swagger regeneration, summarising failures, simple renames).
- Hook self-tests: `.claude/hooks/guard_db_test.sh`, `.claude/hooks/guard_sensitive_test.sh`, `.claude/hooks/git_status_test.sh`.
