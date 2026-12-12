# Three tiers, see "Rate limiting" in docs/api_conventions.md. Counters live in Rails.cache (Redis), so they are
# shared by all processes; a store failure fails open (RedisCacheStore logs and returns nil, the request goes on).
#
# * Public tier: `public_rate_limit` in every controller that skips authentication, keyed by client IP.
# * Authenticated tier: every authenticated request, keyed by ApiClient (not key), so rotating keys does not reset it.
# * Authentication failures: rejected credentials count against the IP; past the limit `authenticate!` answers 429
#   before looking at the credentials at all.
#
# Must be included after Authentication so the client tier runs after `authenticate!`.
module RateLimiting
  extend ActiveSupport::Concern

  WINDOW = 1.minute
  PUBLIC_LIMIT = 60
  CLIENT_LIMIT = 600
  AUTH_FAILURE_LIMIT = 20

  included do
    rate_limit to: CLIENT_LIMIT, within: WINDOW, by: -> { current_api_client.id }, scope: :client,
               with: -> { render_rate_limited }, if: -> { current_api_client }
  end

  class_methods do
    # Opt-in for public actions (the counterpart of `skip_before_action :authenticate!`).
    def public_rate_limit(to: PUBLIC_LIMIT, within: WINDOW, **options)
      rate_limit to: to, within: within, name: "public", with: -> { render_rate_limited }, **options
    end
  end

  private

  def render_rate_limited
    response.set_header("Retry-After", WINDOW.to_i.to_s)
    render_error(:too_many_requests, "rate_limited", "Too many requests")
  end

  def auth_failures_exceeded?
    Rails.cache.read(auth_failure_key).to_i >= AUTH_FAILURE_LIMIT
  end

  def record_auth_failure
    Rails.cache.increment(auth_failure_key, 1, expires_in: WINDOW)
  end

  def auth_failure_key = "auth-failures:#{request.remote_ip}"
end
