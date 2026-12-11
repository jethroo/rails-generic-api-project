# CLAUDE.md

Rails 8 API-only application. This file is the entry point for both Claude and human developers:
it says how we work here. Details live in `docs/` and are linked below. Keep this file short;
if a section grows, move it to `docs/` and link it.

> **Status:** the Rails app is not generated yet (see "Bootstrap"). Remove this note once it is.

## Stack (decided)

| Concern         | Choice                                                                 |
|-----------------|------------------------------------------------------------------------|
| Ruby / Rails    | Ruby 3.3.x (`.ruby-version`), Rails 8.1, `--api` mode                  |
| Database        | PostgreSQL 17                                                          |
| Jobs / cache    | **Redis** (Sidekiq as ActiveJob adapter, `redis_cache_store`)          |
| Tests           | RSpec (no Minitest), FactoryBot                                        |
| API docs        | OpenAPI 3 via `rswag`, generated from request specs                    |
| Quality gates   | RuboCop (`rubocop-rails-omakase` + `rubocop-rspec`), Brakeman, bundler-audit |

**Do not use the Solid trifecta** (`solid_queue`, `solid_cache`, `solid_cable`). Rails 8 generates
them by default, so remove or skip them whenever scaffolding. Redis is the single backing service
for queues, cache and any pub/sub. Revisit only by explicit team decision, then update this file.

## Environment

Development runs in the devcontainer (`.devcontainer/`): app + `postgres` + `redis` services.
Connection settings come from env vars: `DB_HOST`, `DB_USERNAME`, `DB_PASSWORD`, `REDIS_URL`.
Never hardcode hosts or credentials; read them from ENV (`config/database.yml`, initializers).
Never commit `config/master.key`, `.env*` files or credentials.

## Commands

```bash
bundle exec rspec                         # full suite (must pass before every commit)
bundle exec rspec spec/requests/foo_spec.rb:42   # single example
bundle exec rubocop -A                    # lint + autocorrect (omit -A to only report)
bundle exec brakeman -q --no-pager        # security static analysis
bundle exec bundler-audit check --update  # vulnerable gems
bundle exec rake rswag:specs:swaggerize   # regenerate swagger/v1/swagger.yaml
bin/rails db:migrate                      # then check db/schema.rb diff is only what you intended
bin/ci                                    # everything above, in CI order (once configured)
```

## Definition of done (every change, no exceptions)

1. Tests written **first or alongside**; `bundle exec rspec` green.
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

- **Every endpoint is versioned, always.** Routes live under `/api/v<N>/...`. Controllers in `app/controllers/api/v1/`.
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

## Testing conventions (RSpec)

- Primary test type is the **request spec** in `spec/requests/api/v1/`; these double as the OpenAPI source.
- Unit specs for models, services and jobs; no controller specs, no view specs.
- Factories in `spec/factories/` (FactoryBot); no fixtures. Keep factories minimal and valid.
- Test behaviour (status, body, side effects), not implementation. Cover the unhappy paths:
  401/403/404/422 and validation errors, not only 2xx.
- No real network calls; stub with WebMock. Tests must not depend on order or on seed data.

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
- Commits: small, imperative subject, one logical change each. Do not commit unless asked.
- Planned: a project skill (`.claude/skills/add-api-endpoint/`) that walks through the checklist for
  a new endpoint (route, controller, serializer, request spec with rswag, docs, conventions).
  Until it exists, follow the definition of done above by hand.

## Bootstrap (one-time, then delete this section)

The app has not been generated. Intended command, run in the repo root:

```bash
rails new . --api --database=postgresql --skip-test --skip-kamal --skip-thruster \
  --skip-solid --skip-docker --skip-action-mailer --skip-action-mailbox --skip-action-text \
  --skip-active-storage --skip-action-cable --skip-jbuilder
```

Then: add `sidekiq`, `redis`, `rspec-rails`, `factory_bot_rails`, `rswag`, `rubocop-rspec`,
`bundler-audit`, `webmock`, `brakeman` (dev/test groups as appropriate); run `rails g rspec:install`
and `rails g rswag:install`; configure `config.active_job.queue_adapter = :sidekiq` and the Redis cache
store; make `config/database.yml` read the `DB_*` env vars for every environment; add CI running the
commands above. Adjust the `--skip-*` flags to what the product actually needs.

Known devcontainer mismatch: `.devcontainer/post-create.sh` was copied from another project. It
expects a Vault-rendered `database.yml`, `config/secrets.yml` and a `tailwindcss:build` step. Drop
the tailwind step (API only) and the secrets file once the app exists.
