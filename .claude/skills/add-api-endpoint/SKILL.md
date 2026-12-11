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

## 2. Propose, then wait
Reply with a short plan and get agreement before coding (skip only for a trivial, convention-covered change):
verb + path, version, auth, request params/body, success and error responses (status + body), lifecycle (`draft`),
and whether a **migration** is needed (that is a separate step: write it, show it, wait for confirmation, see CLAUDE.md).
- Path: `/api/v<N>/<plural_snake_case_resource>`; versioned always. The only exception is *operational*
  endpoints (health/readiness), which live at the root and are listed under "Operational endpoints" in the conventions.
- Choose the simplest option where conventions are silent, and state it.

## 3. Spec first (rswag request spec)
File: `spec/requests/api/v1/<resource>_spec.rb` (operational: `spec/requests/<name>_spec.rb`). Document **every** status the
endpoint can return, including 401/403/404/422 where applicable, and mark new operations as draft:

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
        let(:id) { create(:widget).id }
        run_test!
      end

      response "404", "not found" do
        schema "$ref" => "#/components/schemas/error"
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
- Controller in `app/controllers/api/v1/`, thin: authenticate, authorize, strong params (never `permit!`), call a model or
  `app/services/` object (`call`), render explicitly (no `render json: record`). Errors go through the shared error shape.
- DB constraints and indexes belong in migrations, not only validations. Add unit specs for services/models.

## 5. Regenerate the docs
`RAILS_ENV=test bundle exec rake rswag:specs:swaggerize`, then read the `swagger/v1/swagger.yaml` diff: it must contain
exactly the intended operation(s), with `x-lifecycle`, all responses and schemas. Commit the generated file (never hand-edit it).

## 6. Conventions
If you introduced or changed a convention (naming, error body, pagination, auth, an exception to a rule), update
`docs/api_conventions.md` in the same change and add a line to its changelog.

## 7. Gates (run them, report real results)
`bundle exec rspec` · `bundle exec rubocop` · `bin/brakeman -q --no-pager` · `bin/check_swagger_current`
(plus `bin/api_contract_check` once it exists). Fix failures; do not silence cops or Brakeman warnings to get green.

## 8. Report
Summarize: endpoint(s) added, files touched, gate results, open questions. State that the operation is `draft`; promoting it to
`live` is a separate, reviewed change. Do not commit unless the user asks.
