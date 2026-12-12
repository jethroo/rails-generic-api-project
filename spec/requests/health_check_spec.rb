require "swagger_helper"

RSpec.describe "Health check", type: :request do
  path "/health" do
    get "Readiness check (database and Redis)", operation: { "x-lifecycle": "draft", security: [] } do
      tags "Operational"
      description "Unversioned operational endpoint. Returns 200 when all dependencies respond, 503 otherwise. " \
                  "No authentication; no details about failures are exposed. The result is cached for 5 seconds " \
                  "and requests are limited to 60 per minute per client IP (429)."
      produces "application/json"

      response "200", "all dependencies are reachable" do
        schema "$ref" => "#/components/schemas/health"

        run_test! do |response|
          body = response.parsed_body
          expect(body).to eq("status" => "ok", "checks" => { "database" => "ok", "redis" => "ok" })
          expect(response.headers["Cache-Control"]).to include("no-store")
        end
      end

      response "503", "at least one dependency is unavailable" do
        schema "$ref" => "#/components/schemas/health"

        before do
          allow(Sidekiq).to receive(:redis).and_raise(RedisClient::CannotConnectError, "boom")
        end

        run_test! do |response|
          body = response.parsed_body
          expect(body).to eq("status" => "unavailable", "checks" => { "database" => "ok", "redis" => "error" })
          expect(response.body).not_to include("boom")
        end
      end

      response "429", "rate limit exceeded (60 requests per minute per IP)" do
        schema "$ref" => "#/components/schemas/error"
        header "Retry-After", { "$ref" => "#/components/headers/retry_after" }

        # let!, not before: rubocop-rspec does not see rswag's `response` groups and flags a second `before`.
        let!(:exhausted_budget) { RateLimiting::PUBLIC_LIMIT.times { get "/health" } }

        run_test! do |response|
          expect(exhausted_budget).to eq(RateLimiting::PUBLIC_LIMIT)
          expect(response.parsed_body.dig("error", "code")).to eq("rate_limited")
          expect(response.headers["Retry-After"]).to eq("60")
        end
      end
    end
  end
end
