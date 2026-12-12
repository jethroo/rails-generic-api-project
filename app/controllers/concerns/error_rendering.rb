# One error shape everywhere, see "Errors" in docs/api_conventions.md.
module ErrorRendering
  extend ActiveSupport::Concern

  included do
    rescue_from Pundit::NotAuthorizedError do
      render_error(:forbidden, "forbidden", "You are not allowed to perform this action")
    end

    rescue_from ActiveRecord::RecordNotFound do
      render_error(:not_found, "not_found", "Resource not found")
    end
  end

  private

  # `context` adds machine-readable fields next to code/message (e.g. payment_id).
  def render_error(status, code, message, details: nil, **context)
    body = { code: code, message: message, **context }
    body[:details] = details if details
    render json: { error: body }, status: status
  end
end
