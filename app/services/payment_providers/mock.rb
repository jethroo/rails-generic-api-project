module PaymentProviders
  # Stand-in for a real payment provider: no network. The payment_method token picks the outcome so every path can be
  # exercised: `tok_decline` is declined, `tok_error` is a provider failure, anything else is approved.
  # A real provider implements the same `call(payment) -> PaymentProviders::Result`.
  class Mock
    def call(payment)
      case payment.payment_method
      when "tok_decline" then Result.new(status: :declined, reference: nil, code: "card_declined")
      when "tok_error" then Result.new(status: :error, reference: nil, code: "provider_unavailable")
      else Result.new(status: :approved, reference: "mock_#{SecureRandom.hex(8)}", code: nil)
      end
    end
  end
end
