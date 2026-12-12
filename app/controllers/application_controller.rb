class ApplicationController < ActionController::API
  include Pundit::Authorization
  include ErrorRendering
  include Authentication
  include RateLimiting # after Authentication: the per-client limit needs the authenticated client

  # Deny by default: an action that forgets to authorize fails loudly instead of being open.
  after_action :verify_authorized
end
