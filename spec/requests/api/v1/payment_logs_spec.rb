require "swagger_helper"

RSpec.describe "Payment logs", type: :request do
  let(:reader) { create(:api_client, scopes: %w[payments:read]) }
  let(:payment) { create(:payment, api_client: reader) }

  path "/api/v1/payments/{payment_id}/logs" do
    parameter name: :payment_id, in: :path, type: :string

    get "Lists the log of a payment", operation: { "x-lifecycle": "draft" } do
      tags "Payments"
      description "Everything that happened to the payment (attempts, provider outcomes, replays), oldest first. " \
                  "Requires scope `payments:read`; logs of other clients' payments are not visible (404)."
      produces "application/json"
      parameter name: "page[number]", in: :query, type: :integer, required: false, description: "Default 1"
      parameter name: "page[size]", in: :query, type: :integer, required: false,
                description: "Default 25, maximum 100 (larger values are capped)"

      let(:Authorization) { auth_header_for(reader) }
      let(:payment_id) { payment.id.to_s }

      response "200", "log entries" do
        schema type: :object, required: %w[data meta],
               properties: { data: { type: :array, items: { "$ref" => "#/components/schemas/payment_log" } },
                             meta: { "$ref" => "#/components/schemas/pagination_meta" } }

        before do
          create(:payment_log, payment: payment, event: "attempt_started", created_at: 2.minutes.ago)
          create(:payment_log, payment: payment, event: "provider_succeeded", created_at: 1.minute.ago,
                               detail: { "reference" => "mock_1" })
          create(:payment_log)
create(:payment_log) # another client's log
        end

        run_test! do |response|
          expect(response.parsed_body["data"].pluck("event")).to eq(%w[attempt_started provider_succeeded])
          expect(response.parsed_body["data"].last).to include("payment_id" => payment.id.to_s, "attempt" => 1,
                                                                "detail" => { "reference" => "mock_1" })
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
        let(:Authorization) { auth_header_for(create(:api_client, scopes: %w[payments:write])) }

        run_test!
      end

      response "404", "no such payment for this client (including payments of other clients)" do
        schema "$ref" => "#/components/schemas/error"
        let(:payment_id) { create(:payment).id.to_s }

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
end
