module Api
  module V1
    # The log of one payment: attempts, provider outcomes, replays. Visible only to the owning client.
    class PaymentLogsController < ApplicationController
      include Paginatable

      def index
        authorize PaymentLog
        payment = policy_scope(Payment).find(params[:payment_id])
        logs, meta = paginate(policy_scope(PaymentLog).where(payment: payment).order(:created_at, :id))

        render json: { data: logs.map { |log| PaymentLogSerializer.call(log) }, meta: meta }
      end
    end
  end
end
