# Secure by default: every action requires a valid bearer token unless the controller opts
# out with `skip_before_action :authenticate!` (only for public/operational endpoints).
module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :authenticate!
  end

  private

  attr_reader :current_api_key

  def current_api_client = current_api_key&.api_client

  # Pundit's principal.
  def pundit_user = current_api_client

  def authenticate!
    return render_rate_limited if auth_failures_exceeded?

    @current_api_key = ApiKeys::Authenticate.call(bearer_token)
    return if @current_api_key

    record_auth_failure
    response.set_header("WWW-Authenticate", 'Bearer realm="api"')
    render_error(:unauthorized, "unauthorized", "Missing or invalid credentials")
  end

  def bearer_token
    scheme, token = request.authorization.to_s.split(" ", 2)
    token.strip if scheme&.casecmp?("Bearer") && token.present?
  end
end
