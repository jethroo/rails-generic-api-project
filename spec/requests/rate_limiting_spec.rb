require "rails_helper"

# Behaviour of the three tiers described in "Rate limiting" in docs/api_conventions.md.
# The 429 responses are documented in the rswag specs of the individual endpoints.
RSpec.describe "Rate limiting", type: :request do
  let(:client) { create(:api_client) }
  let(:headers) { { "Authorization" => auth_header_for(client) } }

  def request_times(count, path, **options)
    count.times { get path, **options }
  end

  describe "public tier (GET /health, per IP)" do
    it "allows up to the limit" do
      request_times(RateLimiting::PUBLIC_LIMIT, "/health")

      expect(response).to have_http_status(:ok)
    end

    it "answers 429 with the error shape and Retry-After beyond the limit" do
      request_times(RateLimiting::PUBLIC_LIMIT + 1, "/health")

      expect(response).to have_http_status(:too_many_requests)
      expect(response.parsed_body).to include("error" => hash_including("code" => "rate_limited"))
      expect(response.headers["Retry-After"]).to eq(RateLimiting::WINDOW.to_i.to_s)
    end

    it "counts per client IP" do
      request_times(RateLimiting::PUBLIC_LIMIT + 1, "/health", headers: { "REMOTE_ADDR" => "203.0.113.1" })

      get "/health", headers: { "REMOTE_ADDR" => "203.0.113.2" }

      expect(response).to have_http_status(:ok)
    end

    it "starts a new window after the time has passed" do
      request_times(RateLimiting::PUBLIC_LIMIT + 1, "/health")

      travel(RateLimiting::WINDOW + 1.second)
      get "/health"

      expect(response).to have_http_status(:ok)
    end

    it "never limits /up (liveness has no dependencies)" do
      request_times(RateLimiting::PUBLIC_LIMIT + 1, "/up")

      expect(response).to have_http_status(:ok)
    end

    it "fails open when the cache store cannot count" do
      allow(Rails.cache).to receive(:increment).and_return(nil)

      request_times(RateLimiting::PUBLIC_LIMIT + 1, "/health")

      expect(response).to have_http_status(:ok)
    end
  end

  describe "authenticated tier (per API client)" do
    it "answers 429 once a client exceeds its limit" do
      request_times(RateLimiting::CLIENT_LIMIT, "/api/v1/me", headers: headers)
      expect(response).to have_http_status(:ok)

      get "/api/v1/me", headers: headers

      expect(response).to have_http_status(:too_many_requests)
      expect(response.parsed_body.dig("error", "code")).to eq("rate_limited")
    end

    it "does not share the budget between clients, nor between keys of one client" do
      request_times(RateLimiting::CLIENT_LIMIT + 1, "/api/v1/me", headers: headers)

      get "/api/v1/me", headers: { "Authorization" => auth_header_for(create(:api_client)) }
      expect(response).to have_http_status(:ok)

      get "/api/v1/me", headers: { "Authorization" => auth_header_for(client) }
      expect(response).to have_http_status(:too_many_requests)
    end

    it "is independent of the public tier" do
      request_times(RateLimiting::PUBLIC_LIMIT + 1, "/health")

      get "/api/v1/me", headers: headers

      expect(response).to have_http_status(:ok)
    end
  end

  describe "authentication-failure throttle (per IP)" do
    let(:bad_headers) { { "Authorization" => "Bearer hdk_wrong" } }

    it "answers 401 until the failure limit is reached and 429 afterwards" do
      request_times(RateLimiting::AUTH_FAILURE_LIMIT, "/api/v1/me", headers: bad_headers)
      expect(response).to have_http_status(:unauthorized)

      get "/api/v1/me", headers: bad_headers

      expect(response).to have_http_status(:too_many_requests)
      expect(response.headers["Retry-After"]).to eq(RateLimiting::WINDOW.to_i.to_s)
    end

    it "blocks the IP even for a valid key, so guessing cannot continue past the limit" do
      request_times(RateLimiting::AUTH_FAILURE_LIMIT, "/api/v1/me", headers: bad_headers)

      get "/api/v1/me", headers: headers

      expect(response).to have_http_status(:too_many_requests)
    end

    it "does not count successful requests" do
      request_times(RateLimiting::AUTH_FAILURE_LIMIT + 5, "/api/v1/me", headers: headers)

      expect(response).to have_http_status(:ok)
    end

    it "does not affect other IPs" do
      request_times(RateLimiting::AUTH_FAILURE_LIMIT + 1, "/api/v1/me",
                    headers: bad_headers.merge("REMOTE_ADDR" => "203.0.113.1"))

      get "/api/v1/me", headers: headers.merge("REMOTE_ADDR" => "203.0.113.2")

      expect(response).to have_http_status(:ok)
    end

    it "does not block public endpoints" do
      request_times(RateLimiting::AUTH_FAILURE_LIMIT + 1, "/api/v1/me", headers: bad_headers)

      get "/health"

      expect(response).to have_http_status(:ok)
    end
  end
end
