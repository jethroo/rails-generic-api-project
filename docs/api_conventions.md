# API conventions

Living document. Every PR that introduces or changes a convention updates this file.
Status per item: **Decided** (follow it) or **Proposed** (default until the team objects).
Add a short "why" so later changes can be judged against the reason.

## Versioning & URLs
- **Decided:** every endpoint is versioned in the path: `/api/v1/...`. Breaking changes → new version, never in place.
- **Decided:** *operational* endpoints are the only exception to versioning. They serve infrastructure (load balancers,
  orchestrators, monitoring), not API consumers, and live at the root, unversioned: `GET /health`. They are documented in
  OpenAPI under the tag `Operational`, take no authentication and never expose internals. Anything a client
  consumes is versioned, no exception.
- **Proposed:** plural, lowercase, snake_case resource names: `/api/v1/purchase_orders/:id`.
- Non-CRUD actions are modelled as sub-resources or member routes (`POST /orders/:id/cancellation`).

## Operational endpoints
| Endpoint      | Purpose | Response |
|---------------|---------|----------|
| `GET /up`     | Liveness: process boots (Rails built-in, no dependencies) | 200 / 500 |
| `GET /health` | Readiness: probes database and Redis | 200 `{"status":"ok","checks":{"database":"ok","redis":"ok"}}`; 503 with `"status":"unavailable"` and the failing check set to `"error"` |

Failure details are logged, never returned. Responses are `Cache-Control: no-store`. Adding a dependency to the
readiness check means adding it to `HealthCheck` and to the `health` schema in `spec/swagger_helper.rb`.

## Format
- **Proposed:** JSON only; `Content-Type: application/json`. Keys are `snake_case`.
- Timestamps ISO 8601 UTC (`2026-12-11T09:00:00Z`). IDs are opaque (treat as strings in docs).
- No root-key wrapping for single resources; collections are wrapped (`{ "data": [...], "meta": {...} }`).
- Serializer approach: _open decision_ (plain Ruby serializers vs a gem). Fill in when the first endpoint lands.

## HTTP status codes
| Case                         | Status |
|------------------------------|--------|
| Read / update ok             | 200    |
| Created                      | 201 (+ `Location` header) |
| Deleted / no content         | 204    |
| Malformed request            | 400    |
| Unauthenticated              | 401    |
| Authenticated but not allowed| 403    |
| Not found                    | 404    |
| Validation failed            | 422    |
| Rate limited                 | 429    |

## Errors
- **Proposed:** one error shape everywhere (consider RFC 9457 `application/problem+json`):
  ```json
  { "error": { "code": "validation_failed", "message": "Name can't be blank",
               "details": [{ "field": "name", "message": "can't be blank" }] } }
  ```
- `code` is a stable machine-readable string; `message` is for humans and may change.
- Never leak stack traces or internal class names. Rescue centrally in `ApplicationController`.

## Pagination, filtering, sorting
- _Open decision._ Suggested: `?page[number]=1&page[size]=25` (max 100), `?filter[status]=open`,
  `?sort=-created_at`; pagination info in `meta`. Decide when the first list endpoint is built.

## Authentication & authorization
- _Open decision._ Record scheme (token / JWT / OAuth), header format, and authorization library here.

## OpenAPI
- Source of truth is the rswag request specs in `spec/requests/api/v1/`.
- Output: `swagger/v1/swagger.yaml`, committed. Regenerate with `bundle exec rake rswag:specs:swaggerize`.
- Every endpoint documents: summary, tags, parameters, request schema, **all** response codes
  it can return (including 401/403/404/422), and examples.
- Shared schemas (error, pagination meta) live in `swagger_helper.rb` as `components`; reuse via `$ref`.

## Lifecycle & contract stability (Proposed)
Each operation declares `x-lifecycle` in its rswag spec:

| Value        | Meaning                                   | Rules |
|--------------|-------------------------------------------|-------|
| `draft`      | Not released; no consumers               | May change freely |
| `live`       | Released to consumers                     | **Frozen**: only additive, backward-compatible changes |
| `deprecated` | Live but scheduled for removal            | Frozen; has `deprecated: true`, `Sunset` header, removal date |

Transitions only go forward: `draft → live → deprecated → (removed after sunset)`. `live → draft` is forbidden.

**Promoting to live** is its own PR (flag change only plus reviewer sign-off; CODEOWNERS on `swagger/`).

**CI check** (`bin/api_contract_check`, runs on every PR):
1. Fetch `swagger/v1/swagger.yaml` from the target branch; keep only operations with `x-lifecycle: live|deprecated`.
2. Run `oasdiff breaking <base> <pr-spec>`; any finding fails the build.
3. Fail on forbidden lifecycle transitions.
4. Escape hatch: a reviewer-applied `breaking-change-approved` label (for e.g. security fixes); record the reason in the PR.

**Breaking** includes: removing/renaming an operation, path, field, or enum value; making a field/param
required; narrowing a type; changing a status code or auth requirement. **Not breaking:** new endpoints, new optional
request params, new response fields (clients must ignore unknown fields).

**To change a live contract:** add the next version (`/api/v2/...`) as `draft`, deprecate v1 with a sunset date.

## Changelog of conventions
- 2026-12-11: initial skeleton.
- 2026-12-11: versioning decided; lifecycle/contract-stability flow proposed.
- 2026-12-11: operational endpoints (`/up`, `/health`) are the only unversioned exception.
