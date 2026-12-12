require "swagger_helper"

RSpec.describe "Payments", type: :request do
  let(:writer) { create(:api_client, scopes: %w[payments:write]) }
  let(:reader) { create(:api_client, scopes: %w[payments:read]) }
  let(:body) { { amount: 2_500, currency: "EUR", payment_method: "tok_visa", description: "Order 42" } }

  path "/api/v1/payments" do
    post "Sends a payment to the payment provider (mock)", operation: { "x-lifecycle": "draft" } do
      tags "Payments"
      description "Creates a payment at the provider. Requires scope `payments:write` and an `Idempotency-Key` header " \
                  "(1-255 characters), unique per client for 24 hours. Repeating a request with the same key and " \
                  "parameters after a success returns the stored response (same status and body) with " \
                  "`Idempotent-Replayed: true` and does not charge again. A declined or failed attempt is not " \
                  "cached: the same key can be retried. The same key with different parameters is rejected (422), " \
                  "and while the first request is still running the answer is 409. The mock provider declines the " \
                  "token `tok_decline` and fails on `tok_error`; every other token succeeds."
      consumes "application/json"
      produces "application/json"
      parameter name: "Idempotency-Key", in: :header, type: :string, required: true
      parameter name: :payment, in: :body, required: true, schema: { "$ref" => "#/components/schemas/payment_request" }

      let(:payment) { body }
      let(:"Idempotency-Key") { "key-1" }
      let(:Authorization) { auth_header_for(writer) }

      response "201", "payment succeeded" do
        schema "$ref" => "#/components/schemas/payment"
        header "Location", { type: :string, description: "URL of the created payment" }
        header "Idempotent-Replayed", { type: :string, required: false, description: "`true` when this is the stored response of an " \
                                                                     "earlier request with the same Idempotency-Key" }

        run_test! do |response|
          created = Payment.find(response.parsed_body["id"])
          expect(response.parsed_body).to include("status" => "succeeded", "amount" => 2_500, "currency" => "EUR")
          expect(created.api_client).to eq(writer)
          expect(response.headers["Location"]).to eq("/api/v1/payments/#{created.id}")
          expect(response.headers).not_to have_key("Idempotent-Replayed")
        end
      end

      response "400", "Idempotency-Key header missing or longer than 255 characters" do
        schema "$ref" => "#/components/schemas/error"
        let(:"Idempotency-Key") { "" }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq("idempotency_key_invalid")
          expect(Payment.count).to eq(0)
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/error"
        let(:Authorization) { nil }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("unauthorized") }
      end

      response "402", "the provider declined the payment" do
        schema "$ref" => "#/components/schemas/error"
        let(:payment) { body.merge(payment_method: "tok_decline") }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq("payment_declined")
          expect(response.parsed_body.dig("error", "payment_id")).to eq(Payment.last.id.to_s)
          expect(Payment.last.status).to eq("failed")
        end
      end

      response "403", "the client lacks the payments:write scope" do
        schema "$ref" => "#/components/schemas/error"
        let(:Authorization) { auth_header_for(reader) }

        run_test! { expect(Payment.count).to eq(0) }
      end

      response "409", "a request with the same Idempotency-Key is still being processed" do
        schema "$ref" => "#/components/schemas/error"

        before do
          create(:payment, api_client: writer, idempotency_key: "key-1", status: "processing", locked_at: Time.current,
                           response_status: nil, response_body: nil, amount: 2_500, currency: "EUR",
                           payment_method: "tok_visa", description: "Order 42",
                           request_fingerprint: Payments::Create.fingerprint(Payment.new(body)))
        end

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("request_in_progress") }
      end

      response "422", "validation failed, or the Idempotency-Key was already used with different parameters" do
        schema "$ref" => "#/components/schemas/error"
        let(:payment) { body.merge(currency: "JPY", amount: 0) }

        run_test! do |response|
          fields = response.parsed_body.dig("error", "details").pluck("field")
          expect(response.parsed_body.dig("error", "code")).to eq("validation_failed")
          expect(fields).to contain_exactly("currency", "amount")
        end
      end

      response "429", "rate limit exceeded" do
        schema "$ref" => "#/components/schemas/error"
        header "Retry-After", { "$ref" => "#/components/headers/retry_after" }

        before { exhaust_client_rate_limit(writer) }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("rate_limited") }
      end

      response "502", "the provider failed; the same key can be retried" do
        schema "$ref" => "#/components/schemas/error"
        let(:payment) { body.merge(payment_method: "tok_error") }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq("provider_error")
          expect(Payment.last.status).to eq("failed")
        end
      end
    end

    get "Lists the calling client's payments", operation: { "x-lifecycle": "draft" } do
      tags "Payments"
      description "Newest first. Only payments of the calling client are returned. Requires scope `payments:read`."
      produces "application/json"
      parameter name: "page[number]", in: :query, type: :integer, required: false, description: "Default 1"
      parameter name: "page[size]", in: :query, type: :integer, required: false,
                description: "Default 25, maximum 100 (larger values are capped)"

      let(:Authorization) { auth_header_for(reader) }

      response "200", "payments of the calling client" do
        schema type: :object, required: %w[data meta],
               properties: { data: { type: :array, items: { "$ref" => "#/components/schemas/payment" } },
                             meta: { "$ref" => "#/components/schemas/pagination_meta" } }

        let!(:mine) { create_list(:payment, 2, api_client: reader) }

        before { create(:payment) }


        run_test! do |response|
          expect(response.parsed_body["data"].pluck("id")).to eq(mine.reverse.map { |p| p.id.to_s })
          expect(response.parsed_body["meta"]).to eq("page" => 1, "size" => 25, "total" => 2)
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/error"
        let(:Authorization) { nil }

        run_test!
      end

      response "403", "the client lacks the payments:read scope" do
        schema "$ref" => "#/components/schemas/error"
        let(:Authorization) { auth_header_for(writer) }

        run_test!
      end

      response "429", "rate limit exceeded" do
        schema "$ref" => "#/components/schemas/error"
        header "Retry-After", { "$ref" => "#/components/headers/retry_after" }

        before { exhaust_client_rate_limit(reader) }

        run_test!
      end
    end
  end

  path "/api/v1/payments/{id}" do
    parameter name: :id, in: :path, type: :string

    get "Shows one of the calling client's payments", operation: { "x-lifecycle": "draft" } do
      tags "Payments"
      description "Requires scope `payments:read`. A payment of another client is reported as 404."
      produces "application/json"

      let(:Authorization) { auth_header_for(reader) }
      let(:id) { create(:payment, api_client: reader).id.to_s }

      response "200", "payment found" do
        schema "$ref" => "#/components/schemas/payment"

        run_test! { |response| expect(response.parsed_body["id"]).to eq(id) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/error"
        let(:Authorization) { nil }

        run_test!
      end

      response "403", "the client lacks the payments:read scope" do
        schema "$ref" => "#/components/schemas/error"
        let(:Authorization) { auth_header_for(writer) }

        run_test!
      end

      response "404", "no such payment for this client (including payments of other clients)" do
        schema "$ref" => "#/components/schemas/error"
        let(:id) { create(:payment).id.to_s }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("not_found") }
      end

      response "429", "rate limit exceeded" do
        schema "$ref" => "#/components/schemas/error"
        header "Retry-After", { "$ref" => "#/components/headers/retry_after" }

        before { exhaust_client_rate_limit(reader) }

        run_test!
      end
    end
  end
end
