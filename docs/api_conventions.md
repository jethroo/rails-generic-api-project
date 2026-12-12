# API conventions

Living document. Every PR that introduces or changes a convention updates this file.
Status per item: **Decided** (follow it) or **Proposed** (default until the team objects).
Add a short "why" so later changes can be judged against the reason.

## Versioning & URLs
- **Decided:** every endpoint is versioned in the path: `/api/v1/...`. Breaking changes → new version, never in place.
- **Decided:** *operational* endpoints are the only exception to versioning. They serve infrastructure (load balancers,
  orchestrators, monitoring), not API consumers, and live at the root, unversioned: `GET /health`. They are documented in
  OpenAPI under the tag `Operational` (with `security: []`), take no authentication and never expose internals. Anything a client
  consumes is versioned, no exception.
- **Proposed:** plural, lowercase, snake_case resource names: `/api/v1/purchase_orders/:id`.
- Non-CRUD actions are modelled as sub-resources or member routes (`POST /orders/:id/cancellation`).

## Operational endpoints
| Endpoint      | Purpose | Response |
|---------------|---------|----------|
| `GET /up`     | Liveness: process boots (Rails built-in, no dependencies) | 200 / 500 |
| `GET /health` | Readiness: probes database and Redis | 200 `{"status":"ok","checks":{"database":"ok","redis":"ok"}}`; 503 with `"status":"unavailable"` and the failing check set to `"error"` |

`/health` is rate limited (public tier, below) and its result is cached for 5 seconds (`HealthController::CACHE_TTL`), so
the dependencies are probed at most once per window however many callers ask; readiness can lag by up to that long.
`/up` is exempt from rate limiting (no dependencies). Failure details are logged, never returned. Responses are `Cache-Control: no-store`. Adding a dependency to the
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
- **Decided:** one error shape everywhere, rendered via `ErrorRendering#render_error` and documented as
  `#/components/schemas/error` (RFC 9457 `problem+json` was considered; revisit only with a versioned change):
  ```json
  { "error": { "code": "validation_failed", "message": "Name can't be blank",
               "details": [{ "field": "name", "message": "can't be blank" }] } }
  ```
- `code` is a stable machine-readable string; `message` is for humans and may change.
- Never leak stack traces or internal class names. Rescue centrally in `ApplicationController`.
- **Proposed:** ids are strings in JSON (`"id": "42"`), so the database key type can change without breaking clients.

## Pagination, filtering, sorting
- _Open decision._ Suggested: `?page[number]=1&page[size]=25` (max 100), `?filter[status]=open`,
  `?sort=-created_at`; pagination info in `meta`. Decide when the first list endpoint is built.

## Authentication & authorization
- **Decided: secure by default.** Every endpoint requires authentication unless explicitly stated otherwise.
  Why: a forgotten check must fail closed, not open. Enforced in three places:
  1. `ApplicationController` authenticates every action (`authenticate!`); a public action must opt out with an
     explicit `skip_before_action :authenticate!` and a comment saying why.
  2. OpenAPI declares a global `security: [bearerAuth]` (`spec/swagger_helper.rb`). A public operation says
     `security: []` in its rswag spec, so openness is visible in the docs and in the diff.
  3. `spec/requests/authentication_guard_spec.rb` requests every `/api/...` route without a token and expects 401,
     and fails on any unversioned route not listed in `RouteInventory::OPERATIONAL_PATHS`.
- **Decided:** public client-facing endpoints are exceptions: they need a written reason in the PR and are listed
  in `RouteInventory::PUBLIC_API_PATHS`. Operational endpoints (`/up`, `/health`) are public by definition.
- **Decided:** credentials travel only in the `Authorization: Bearer <token>` header, never in query strings or
  bodies of regular endpoints. Token params are in `filter_parameters`.
- **Decided:** 401 = missing or invalid credentials; 403 = authenticated but not allowed; 404 may be used instead of
  403 when the caller must not learn that the resource exists. Every authenticated operation documents 401, and 403
  where a policy can deny.
- **Decided:** no multi-tenancy for now. Authorization is per resource and role; tenant scoping can be added later
  through policy scopes without changing controllers.
- **Decided: callers are services, authenticated with revocable API keys.** There are no human users and no
  login. Why: callers are other services; opaque, DB-backed keys can be revoked at any time with immediate effect
  (no JWT revocation problem) and need no IdP.
  - `ApiClient` = one calling service (`name`, `scopes`, `disabled_at`). `ApiKey` = a credential of a client
    (many per client, so keys can be rotated with overlap). Disabling a client rejects all its keys.
  - Key format: `hdk_` + 32 random bytes (urlsafe base64). Only the SHA-256 digest is stored; the plaintext is shown
    once at issue time. The `hdk_` prefix makes keys recognisable to secret scanners.
  - Looked up on every request (`ApiKeys::Authenticate`), so revocation is immediate. `last_used_at` is written at
    most once per minute per key.
  - Rejections are indistinguishable to the caller (unknown, revoked, expired, disabled all give the same 401).
  - Credentials are managed from the backend only, never over HTTP: `bin/rails api_clients:create|disable`,
    `api_keys:issue|list|revoke` (usage in `lib/tasks/api_credentials.rake`). Rotate = issue a new key, switch the
    caller over, revoke the old key.
- **Decided: authorization with Pundit.** The principal (`pundit_user`) is the calling `ApiClient`. Policies live in
  `app/policies/`, inherit `ApplicationPolicy` (denies everything) and check scopes (`client.scope?("widgets:write")`).
  Every action must call `authorize` (`after_action :verify_authorized` fails loudly otherwise); `Pundit::NotAuthorizedError`
  renders 403. Scope naming: `<resource>:<read|write>`.
- _Open, later:_ an OAuth2 client-credentials token endpoint may be added alongside API keys. Both are bearer tokens, so
  `authenticate!` would try one strategy chosen by token prefix and resolve to the same `ApiClient`; policies stay unchanged.

## Rate limiting
- **Decided:** Rails' built-in `rate_limit` (no gem), concern `RateLimiting`, counters in `Rails.cache` (Redis), fixed
  60-second window. Every limited response is `429` with the standard error (`code: rate_limited`) and
  `Retry-After: 60`. Why built-in: no new dependency; the real volumetric defence belongs at the edge (LB/WAF/CDN),
  this is fairness and protection of our dependencies.
- Three tiers:

  | Tier | Applies to | Key | Limit |
  |------|-----------|-----|-------|
  | Public | actions that skip `authenticate!`, via `public_rate_limit` | client IP | 60/min (`PUBLIC_LIMIT`) |
  | Authenticated | every authenticated request | `ApiClient` id (not key, so rotation does not reset it) | 600/min (`CLIENT_LIMIT`) |
  | Authentication failures | rejected credentials | client IP | 20/min (`AUTH_FAILURE_LIMIT`) |

  Past the failure limit `authenticate!` answers 429 *before* looking at the credentials, even for a valid key (that is
  what stops guessing); public endpoints are unaffected.
- **Decided:** every public route must call `public_rate_limit` (enforced by `authentication_guard_spec`), except the
  entries in `RouteInventory::RATE_LIMIT_EXEMPT_PATHS`. Every operation documents a `429` response with the shared
  `Retry-After` header (`#/components/headers/retry_after`).
- **Decided:** the limiter fails open: if the cache store is unavailable, requests pass (the error handler logs it).
- The client IP is `request.remote_ip`: behind a proxy/LB, trusted proxies must be configured or all callers share one bucket.
- _Open, later:_ per-client limit overrides (needs a column on `api_clients`, i.e. a migration).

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
- 2026-12-11: secure by default decided (global bearer `security`, `security: []` for public, auth guard spec); token scheme and authorization library still open.
- 2026-12-11: authentication decided: revocable API keys per service (`ApiClient`/`ApiKey`), managed via rake tasks; authorization decided: Pundit with scope checks; error shape decided; string ids proposed; first endpoint `GET /api/v1/me`.
- 2026-12-12: rate limiting decided (three tiers, built-in `rate_limit`, Redis cache store, 429 + `Retry-After`); `/health` result cached for 5s.
