# One error shape everywhere, see "Errors" in docs/api_conventions.md.
module ErrorRendering
  extend ActiveSupport::Concern

  included do
    rescue_from Pundit::NotAuthorizedError do
      render_error(:forbidden, "forbidden", "You are not allowed to perform this action")
    end
  end

  private

  def render_error(status, code, message, details: nil)
    body = { code: code, message: message }
    body[:details] = details if details
    render json: { error: body }, status: status
  end
end
