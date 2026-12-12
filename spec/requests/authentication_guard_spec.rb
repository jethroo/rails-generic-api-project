require "rails_helper"

# Secure by default: this spec fails when a route is reachable without authentication by
# accident. Public routes must be listed in RouteInventory (spec/support) with a written reason.
RSpec.describe "Authentication guard", type: :request do
  it "only exposes /api/v<N>/... or listed operational routes" do
    unexpected = RouteInventory.other.map(&:spec_path).uniq -
                 RouteInventory::OPERATIONAL_PATHS - RouteInventory::PUBLIC_API_PATHS
    expect(unexpected).to be_empty,
                          "Unversioned routes must be operational and listed in RouteInventory: #{unexpected.join(', ')}"
  end

  RouteInventory.api.reject { |route| RouteInventory::PUBLIC_API_PATHS.include?(route.spec_path) }.each do |route|
    it "rejects unauthenticated #{route.verb.upcase} #{route.spec_path} with 401" do
      public_send(route.verb, route.path)

      expect(response).to have_http_status(:unauthorized)
    end
  end

  # Public = no authentication, so nothing else limits the caller: every public route must be rate limited.
  RouteInventory.public_paths.each do |path|
    it "rate limits public GET #{path} per IP" do
      RateLimiting::PUBLIC_LIMIT.times { get path }
      expect(response).not_to have_http_status(:too_many_requests)

      get path

      expect(response).to have_http_status(:too_many_requests)
    end
  end
end
