---
name: add-api-endpoint
description: Add or change an API endpoint in this Rails API the project way - spec-first with rswag, versioned route, thin controller, OpenAPI regenerated, conventions updated, all quality gates run. Use whenever the user asks for a new endpoint, a new action on a resource, or a change to an existing endpoint's request/response.
argument-hint: "[verb path - short purpose]"
allowed-tools: Read Grep Glob Edit Write Bash(bundle exec *) Bash(bin/*)
---

Follow these steps in order. `CLAUDE.md` ("Definition of done") is authoritative; this skill is the walkthrough.
Task: $ARGUMENTS

## 1. Read before writing
- `docs/api_conventions.md` (format, errors, status codes, lifecycle) and the neighbouring controllers/specs in
  `app/controllers/api/` and `spec/requests/`. Match them. If this is the first endpoint of its kind, say so.
- If the request touches an existing operation, check its `x-lifecycle` in `swagger/v1/swagger.yaml`.
  **`live` or `deprecated` -> breaking changes are forbidden**: only additive changes, otherwise propose a new version.

## 1b. Auth
Endpoints are **authenticated by default** (API key of an `ApiClient`, see "Authentication & authorization" in the conventions).
`authenticate!` and `verify_authorized` are inherited from `ApplicationController`: you add a policy, not authentication.
Decide the **scope** the endpoint needs (`<resource>:read` / `<resource>:write`) and put it in the plan.

## 2. Propose, then wait
Reply with a short plan and get agreement before coding (skip only for a trivial, convention-covered change):
verb + path, version, **auth** (default: authenticated, name the scope/policy that may call it; *public* only with an explicit
reason and the user's agreement), request params/body, success and error responses (status + body), lifecycle (`draft`),
and whether a **migration** is needed (that is a separate step: write it, show it, wait for confirmation, see CLAUDE.md).
- Path: `/api/v<N>/<plural_snake_case_resource>`; versioned always. The only exception is *operational*
  endpoints (health/readiness), which live at the root and are listed under "Operational endpoints" in the conventions.
- Choose the simplest option where conventions are silent, and state it.

## 3. Spec first (rswag request spec)
File: `spec/requests/api/v1/<resource>_spec.rb` (operational: `spec/requests/<name>_spec.rb`). Document **every** status the
endpoint can return, including **401 (always, for authenticated operations)** and 403/404/422 where applicable, and mark new
operations as draft. The global `security: [bearerAuth]` applies automatically, so an authenticated spec sends
`let(:Authorization) { auth_header_for(create(:api_client, scopes: %w[widgets:read])) }` (helper in `spec/support/authentication_helpers.rb`)
and includes a 401 example with `let(:Authorization) { nil }`, plus a 403 example (client without the scope) wherever the policy can deny.
A public operation sets `operation: { "x-lifecycle": "draft", security: [] }`.
**Every operation also documents a 429** (rate limit): `schema "$ref" => "#/components/schemas/error"`, `header "Retry-After", { "$ref" =>
"#/components/headers/retry_after" }`, and a `before { exhaust_client_rate_limit(client) }` (helper in `spec/support/rate_limit_helpers.rb`;
for a public operation send `RateLimiting::PUBLIC_LIMIT` requests instead). Anything list-shaped documents `page[number]` / `page[size]` and
returns `{ data, meta }` (concern `Paginatable`, see the conventions). A `POST` with side effects that must not repeat takes an
`Idempotency-Key` header (see "Idempotency" in the conventions; `Payments::Create` is the reference implementation).

```ruby
require "swagger_helper"

RSpec.describe "Widgets", type: :request do
  path "/api/v1/widgets/{id}" do
    parameter name: :id, in: :path, type: :string

    get "Shows a widget", operation: { "x-lifecycle": "draft" } do
      tags "Widgets"
      produces "application/json"

      response "200", "widget found" do
        schema type: :object, required: %w[id name], properties: { id: { type: :string }, name: { type: :string } }
        let(:Authorization) { auth_header_for(create(:api_client, scopes: %w[widgets:read])) }
        let(:id) { create(:widget).id }
        run_test!
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/error"
        let(:id) { "any" }
        let(:Authorization) { nil }
        run_test!
      end

      response "404", "not found" do
        schema "$ref" => "#/components/schemas/error"
        let(:Authorization) { auth_header_for(create(:api_client, scopes: %w[widgets:read])) }
        let(:id) { "missing" }
        run_test!
      end
    end
  end
end
```
Note: `tags`, `produces`, `description` are methods inside the block; only `operation: {...}` (for `x-` extensions) is a keyword argument. Reuse shared schemas via `$ref` (define them under `components` in `spec/swagger_helper.rb`). Run the spec and watch it fail first.

## 4. Implement
- Route in `config/routes.rb` inside `namespace :api { namespace :v1 { ... } }`.
- Controller in `app/controllers/api/v1/`, thin: authenticate (inherited, **never** `skip_before_action :authenticate!` without the
  user's explicit agreement; a public route calls `public_rate_limit` and goes into `RouteInventory::PUBLIC_API_PATHS`), authorize (for client-owned resources `authorize Model, :action?` first, then load through `policy_scope(Model).find` so another client's record is a 404; `authorize record` with a policy in `app/policies/` inheriting `ApplicationPolicy`, which denies by default; add a policy spec), strong params (never `permit!`), call a model or
  `app/services/` object (`call`), render explicitly (no `render json: record`). Errors go through the shared error shape.
- DB constraints and indexes belong in migrations, not only validations. Add unit specs for services/models.

## 5. Regenerate the docs
`RAILS_ENV=test bundle exec rake rswag:specs:swaggerize`, then read the `swagger/v1/swagger.yaml` diff: it must contain
exactly the intended operation(s), with `x-lifecycle`, all responses and schemas. Commit the generated file (never hand-edit it).

## 6. Conventions
If you introduced or changed a convention (naming, error body, pagination, auth, an exception to a rule), update
`docs/api_conventions.md` in the same change and add a line to its changelog.

## 7. Gates (run them, report real results)
`bundle exec rspec` (includes `authentication_guard_spec`: it must stay green without widening its allowlists) · `bundle exec rubocop` · `bin/brakeman -q --no-pager` · `bin/check_swagger_current`
(plus `bin/api_contract_check` once it exists). `rspec` also enforces the coverage floor in `.simplecov` (raise it when coverage grew, see
`docs/testing.md`); the routine run can go through the `quality-gates` subagent (see `CLAUDE.md`). Fix failures; do not silence cops or Brakeman warnings to get green.

## 8. Report
Summarize: endpoint(s) added, files touched, gate results, open questions. State that the operation is `draft`; promoting it to
`live` is a separate, reviewed change. Do not commit unless the user asks.
