FactoryBot.define do
  factory :payment_log do
    payment
    api_client { payment.api_client }
    event { "attempt_started" }
    attempt { 1 }
    detail { {} }
  end
end
