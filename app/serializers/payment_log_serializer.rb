class PaymentLogSerializer
  def self.call(log)
    {
      id: log.id.to_s,
      payment_id: log.payment_id.to_s,
      event: log.event,
      attempt: log.attempt,
      detail: log.detail,
      created_at: log.created_at.utc.iso8601
    }
  end
end
