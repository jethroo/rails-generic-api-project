# Operational (unversioned) readiness endpoint, see docs/api_conventions.md.
class HealthController < ApplicationController
  # Public by definition: probed by infrastructure, exposes no data.
  skip_before_action :authenticate!
  skip_after_action :verify_authorized

  def show
    result = HealthCheck.call
    response.set_header("Cache-Control", "no-store")
    render json: { status: result.status, checks: result.checks },
           status: result.healthy? ? :ok : :service_unavailable
  end
end
