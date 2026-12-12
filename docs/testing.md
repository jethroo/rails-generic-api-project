# Testing

Living document for test-specific decisions. The short rules (request specs first, no fixtures, no real network) are
in "Testing conventions" in `CLAUDE.md`; decisions with a reason go here. Status per item: **Decided** or **Proposed**.

## Coverage
- **Decided:** SimpleCov, started at the top of `spec/spec_helper.rb` (before any app code loads) and configured in `.simplecov` (configuration only).
  Line **and** branch coverage; the report is written to `coverage/` (gitignored, open `coverage/index.html`).
  Why SimpleCov: the Ruby standard, test-group only, local, so no source or coverage data leaves the repo (hosted
  services such as Codecov were considered and not adopted).
- **Decided: a committed floor, not a relative drop check.** `.simplecov` sets `minimum_coverage line: L, branch: B` to
  the measured values rounded down. When the suite falls below, `bundle exec rspec` exits non-zero (so `bin/ci` and the
  GitHub workflow fail without any extra step). Why not `maximum_coverage_drop`: it compares with
  `coverage/.last_run.json`, which does not exist on a fresh CI checkout.
- The floor is only checked for a full run, `bundle exec rspec` **without arguments**. A single file or example
  (`rspec spec/foo_spec.rb:42`) always covers little and would fail it. `rswag:specs:swaggerize` passes arguments, so it
  is exempt too. Look at the full-suite numbers before committing.
- **Raising** the floor: in the PR that adds coverage, set the new rounded-down values and say so. Do this whenever the
  suite is above the floor by a visible margin, so the floor tracks reality.
- **Lowering** the floor needs a written reason in the PR (same rule as `rubocop:disable`); prefer writing the missing test.
- Do not chase 100%: untested branches that exist for defence in depth may stay, but new behaviour ships with its tests
  (including the 401/403/404/422/429 paths), which is what keeps the numbers up.
- No per-file floor: `app/jobs/application_job.rb` is never loaded until the first job exists and reports 0%.
  Revisit when there is more code.
- _Open, later:_ upload `coverage/` as a CI artifact or a PR summary. Not done: CI is unchanged on purpose.

## Cache and rate limits in tests
- **Decided:** the test environment uses `memory_store` (rate limits and the `/health` result cache need a real store);
  `spec/support/cache.rb` clears `Rails.cache` before every example, so specs stay independent of order.
- Limits are asserted through the constants (`RateLimiting::PUBLIC_LIMIT`, ...), not literals.
