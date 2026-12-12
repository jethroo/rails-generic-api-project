# Operational (unversioned) readiness endpoint, see docs/api_conventions.md.
class HealthController < ApplicationController
  # The dependencies are probed at most once per window, however many callers ask: this (not the rate limit)
  # is what protects the database and Redis from probe load.
  CACHE_TTL = 5.seconds

  # Public by definition: probed by infrastructure, exposes no data.
  skip_before_action :authenticate!
  skip_after_action :verify_authorized
  public_rate_limit

  def show
    result = HealthCheck::Result.new(checks: Rails.cache.fetch("health_check", expires_in: CACHE_TTL) do
      HealthCheck.call.checks
    end)
    response.set_header("Cache-Control", "no-store")
    render json: { status: result.status, checks: result.checks },
           status: result.healthy? ? :ok : :service_unavailable
  end
end
