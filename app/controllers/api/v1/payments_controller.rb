module Api
  module V1
    # Payments sent to the (mock) provider, idempotent per client and Idempotency-Key. See docs/api_conventions.md.
    class PaymentsController < ApplicationController
      include Paginatable

      MAX_KEY_LENGTH = 255

      def index
        authorize Payment
        payments, meta = paginate(policy_scope(Payment).order(created_at: :desc, id: :desc))

        render json: { data: payments.map { |payment| PaymentSerializer.call(payment) }, meta: meta }
      end

      def show
        authorize Payment, :show? # scope first (403), then ownership through the scope (404)
        payment = policy_scope(Payment).find(params[:id])
        authorize payment

        render json: PaymentSerializer.call(payment)
      end

      def create
        authorize Payment
        key = request.headers["Idempotency-Key"].to_s.strip
        unless key.present? && key.length <= MAX_KEY_LENGTH
          return render_error(:bad_request, "idempotency_key_invalid",
                              "Idempotency-Key header is required (1-#{MAX_KEY_LENGTH} characters)")
        end

        result = Payments::Create.call(client: current_api_client, idempotency_key: key, attributes: payment_params.to_h)
        render_create_result(result)
      end

      private

      def payment_params = params.permit(:amount, :currency, :payment_method, :description)

      def render_create_result(result)
        case result.outcome
        when :created
          response.set_header("Location", api_v1_payment_path(result.payment))
          render json: result.response_body, status: :created
        when :replayed
          response.set_header("Idempotent-Replayed", "true")
          render json: result.response_body, status: result.response_status
        when :invalid then render_validation_errors(result.payment)
        when :key_reuse
          render_error(:unprocessable_content, "idempotency_key_reuse",
                       "This Idempotency-Key was already used with different parameters")
        when :in_progress
          render_error(:conflict, "request_in_progress", "A request with this Idempotency-Key is still being processed")
        when :declined
          render_error(:payment_required, "payment_declined", "The payment was declined", payment_id: result.payment.id.to_s)
        else
          render_error(:bad_gateway, "provider_error", "The payment provider failed; retry with the same Idempotency-Key",
                       payment_id: result.payment.id.to_s)
        end
      end

      def render_validation_errors(payment)
        details = payment.errors.map { |error| { field: error.attribute.to_s, message: error.message } }
        render_error(:unprocessable_content, "validation_failed", payment.errors.full_messages.to_sentence, details: details)
      end
    end
  end
end
