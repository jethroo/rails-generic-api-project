FactoryBot.define do
  factory :payment do
    api_client
    sequence(:idempotency_key) { |n| "key-#{n}" }
    request_fingerprint { SecureRandom.hex(32) }
    amount { 1_000 }
    currency { "EUR" }
    payment_method { "tok_visa" }
    status { "succeeded" }
    provider_reference { "mock_0123456789abcdef" }
    response_status { 201 }
    response_body { {} }
    attempts { 1 }
  end
end
