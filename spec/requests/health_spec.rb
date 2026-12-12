require "rails_helper"

RSpec.describe "Health check", type: :request do
  it "returns 200 on /up" do
    get "/up"

    expect(response).to have_http_status(:ok)
  end

  describe "GET /health result cache" do
    it "probes the dependencies once per cache window, however many requests arrive" do
      allow(HealthCheck).to receive(:call).and_call_original

      3.times { get "/health" }

      expect(HealthCheck).to have_received(:call).once
    end

    it "probes again after the cache window and reports a recovered dependency" do
      allow(Sidekiq).to receive(:redis).and_raise(RedisClient::CannotConnectError, "boom")
      get "/health"
      expect(response).to have_http_status(:service_unavailable)

      allow(Sidekiq).to receive(:redis).and_call_original
      travel(HealthController::CACHE_TTL + 1.second)
      get "/health"

      expect(response).to have_http_status(:ok)
    end
  end
end
