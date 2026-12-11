class ApplicationController < ActionController::API
  include Pundit::Authorization
  include ErrorRendering
  include Authentication

  # Deny by default: an action that forgets to authorize fails loudly instead of being open.
  after_action :verify_authorized
end
