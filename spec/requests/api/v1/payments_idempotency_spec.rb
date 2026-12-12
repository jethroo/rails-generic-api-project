require "rails_helper"

# Behaviour that spans several requests (the rswag spec documents single responses).
# Rules: "Idempotency" and "Client-owned resources" in docs/api_conventions.md.
RSpec.describe "Payments: idempotency and client isolation", type: :request do
  let(:client) { create(:api_client, scopes: %w[payments:read payments:write]) }
  let(:headers) { { "Authorization" => auth_header_for(client), "Idempotency-Key" => "key-1" } }
  let(:body) { { amount: 2_500, currency: "EUR", payment_method: "tok_visa", description: "Order 42" } }

  def pay(params = body, request_headers = headers)
    post "/api/v1/payments", params: params, headers: request_headers, as: :json
  end

  describe "replay" do
    it "returns the stored response for the same key after a success, without charging again", :aggregate_failures do
      pay
      first_body = response.parsed_body
      expect(response).to have_http_status(:created)

      pay

      expect(response).to have_http_status(:created)
      expect(response.parsed_body).to eq(first_body)
      expect(response.headers["Idempotent-Replayed"]).to eq("true")
      expect(Payment.count).to eq(1)
      expect(PaymentLog.where(event: "attempt_started").count).to eq(1)
    end

    it "retries the provider with the same key after a failure, then caches the success", :aggregate_failures do
      provider = PaymentProviders::Mock.new
      calls = 0
      allow(provider).to receive(:call).and_wrap_original do |original, payment|
        calls += 1
        calls == 1 ? PaymentProviders::Result.new(status: :error, reference: nil, code: "provider_unavailable") : original.call(payment)
      end
      allow(PaymentProviders::Mock).to receive(:new).and_return(provider)

      pay
      expect(response).to have_http_status(:bad_gateway)

      pay
      expect(response).to have_http_status(:created)

      pay
      expect(response.headers["Idempotent-Replayed"]).to eq("true")
      expect(Payment.count).to eq(1)
    end

    it "rejects the same key with different parameters and leaves the payment untouched" do
      pay

      pay(body.merge(amount: 1))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("idempotency_key_reuse")
      expect(Payment.sole.amount).to eq(2_500)
    end

    it "expires the key after 24 hours" do
      pay
      first_id = response.parsed_body["id"]

      travel(25.hours) { pay }

      expect(response).to have_http_status(:created)
      expect(response.parsed_body["id"]).not_to eq(first_id)
      expect(Payment.count).to eq(2)
    end

    it "rejects a key longer than 255 characters" do
      pay(body, headers.merge("Idempotency-Key" => "k" * 256))

      expect(response).to have_http_status(:bad_request)
    end

    it "does not use up the key for an invalid request" do
      pay(body.merge(amount: -5))
      expect(response).to have_http_status(:unprocessable_content)

      pay

      expect(response).to have_http_status(:created)
    end
  end

  describe "client isolation" do
    let(:other) { create(:api_client, scopes: %w[payments:read payments:write]) }
    let(:other_headers) { { "Authorization" => auth_header_for(other), "Idempotency-Key" => "key-1" } }

    it "lets two clients use the same key independently" do
      pay
      pay(body, other_headers)

      expect(response).to have_http_status(:created)
      expect(response.headers).not_to have_key("Idempotent-Replayed")
      expect(Payment.pluck(:api_client_id)).to contain_exactly(client.id, other.id)
    end

    it "shares payments and logs between keys of the same client, and hides them from other clients", :aggregate_failures do
      pay
      payment_id = response.parsed_body["id"]
      second_key = { "Authorization" => auth_header_for(client) }

      get "/api/v1/payments", headers: second_key
      expect(response.parsed_body["data"].pluck("id")).to eq([ payment_id ])

      get "/api/v1/payments", headers: other_headers
      expect(response.parsed_body["data"]).to eq([])

      get "/api/v1/payments/#{payment_id}", headers: other_headers
      expect(response).to have_http_status(:not_found)

      get "/api/v1/payments/#{payment_id}/logs", headers: other_headers
      expect(response).to have_http_status(:not_found)

      get "/api/v1/payments/#{payment_id}/logs", headers: second_key
      expect(response.parsed_body["data"].pluck("event")).to eq(%w[attempt_started provider_succeeded])
    end

    it "does not replay another client's payment" do
      pay
      other_headers["Idempotency-Key"] = "key-1"

      pay(body.merge(amount: 7), other_headers)

      expect(response).to have_http_status(:created)
      expect(response.parsed_body["amount"]).to eq(7)
    end
  end

  describe "pagination" do
    before { create_list(:payment, 3, api_client: client) }

    it "pages the list" do
      get "/api/v1/payments", params: { page: { number: 2, size: 2 } }, headers: headers

      expect(response.parsed_body["data"].size).to eq(1)
      expect(response.parsed_body["meta"]).to eq("page" => 2, "size" => 2, "total" => 3)
    end

    it "caps the page size at 100 and falls back to defaults for nonsense" do
      get "/api/v1/payments", params: { page: { number: "x", size: 1_000 } }, headers: headers

      expect(response.parsed_body["meta"]).to eq("page" => 1, "size" => 100, "total" => 3)
    end
  end

  it "filters the payment method token from logged parameters" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

    expect(filter.filter(payment_method: "tok_visa", currency: "EUR")).to eq(payment_method: "[FILTERED]", currency: "EUR")
  end
end
