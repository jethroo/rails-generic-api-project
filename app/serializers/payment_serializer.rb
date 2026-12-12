# Explicit representation of a payment (no `render json: record`). The stored idempotent response is this hash.
class PaymentSerializer
  def self.call(payment)
    {
      id: payment.id.to_s,
      status: payment.status,
      amount: payment.amount,
      currency: payment.currency,
      description: payment.description,
      provider_reference: payment.provider_reference,
      created_at: payment.created_at.utc.iso8601
    }
  end
end
