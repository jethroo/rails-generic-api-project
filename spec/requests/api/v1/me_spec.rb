require "swagger_helper"

RSpec.describe "Me", type: :request do
  path "/api/v1/me" do
    get "Shows the calling service", operation: { "x-lifecycle": "draft" } do
      tags "Me"
      description "Returns the identity and scopes the presented credential resolves to."
      produces "application/json"

      response "200", "identity of the calling service" do
        schema type: :object, required: %w[id name scopes],
               properties: { id: { type: :string }, name: { type: :string },
                             scopes: { type: :array, items: { type: :string } } }

        let(:client) { create(:api_client, name: "billing", scopes: %w[widgets:read]) }
        let(:Authorization) { auth_header_for(client) }

        run_test! do |response|
          expect(response.parsed_body).to eq("id" => client.id.to_s, "name" => "billing", "scopes" => %w[widgets:read])
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/error"

        let(:Authorization) { nil }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq("unauthorized")
          expect(response.headers["WWW-Authenticate"]).to start_with("Bearer")
        end
      end

      response "429", "rate limit exceeded (per API client, or too many failed authentications from the IP)" do
        schema "$ref" => "#/components/schemas/error"
        header "Retry-After", { "$ref" => "#/components/headers/retry_after" }

        let(:client) { create(:api_client) }
        let(:bearer) { auth_header_for(client) }
        let(:Authorization) { bearer }

        before { RateLimiting::CLIENT_LIMIT.times { get "/api/v1/me", headers: { "Authorization" => bearer } } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq("rate_limited")
          expect(response.headers["Retry-After"]).to eq("60")
        end
      end
    end
  end
end
