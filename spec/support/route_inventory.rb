# Lists the application's own routes (engine mounts such as rswag have no verb and are skipped).
module RouteInventory
  # Unversioned operational endpoints, see "Operational endpoints" in docs/api_conventions.md.
  OPERATIONAL_PATHS = %w[/up /health].freeze
  # Public client-facing routes under /api/v<N>/. Empty on purpose: add only with a written reason.
  PUBLIC_API_PATHS = [].freeze
  # Public routes that are deliberately not rate limited (liveness probe: no dependencies, served by Rails itself).
  RATE_LIMIT_EXEMPT_PATHS = %w[/up].freeze

  Route = Struct.new(:verb, :spec_path, :path)

  def self.all
    Rails.application.routes.routes.filter_map do |route|
      verb = route.verb.to_s.downcase.presence
      next unless verb

      spec_path = route.path.spec.to_s.sub("(.:format)", "")
      Route.new(verb, spec_path, spec_path.gsub(/:\w+/, "1"))
    end
  end

  # Routes callable without credentials that must be rate limited.
  def self.public_paths
    OPERATIONAL_PATHS + PUBLIC_API_PATHS - RATE_LIMIT_EXEMPT_PATHS
  end

  def self.api
    all.select { |route| route.path.start_with?("/api/") }
  end

  def self.other
    all.reject { |route| route.path.start_with?("/api/") }
  end
end
