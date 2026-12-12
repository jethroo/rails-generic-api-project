# Uses up a client's authenticated-tier budget in one step instead of sending CLIENT_LIMIT requests. The key format is
# Rails' (`rate-limit:<scope>:<name>:<by>`); spec/requests/rate_limiting_spec.rb exercises the real limit, so a
# change of that format shows up as failing 429 examples.
module RateLimitHelpers
  def exhaust_client_rate_limit(client)
    Rails.cache.write("rate-limit:client:#{client.id}", RateLimiting::CLIENT_LIMIT, expires_in: RateLimiting::WINDOW)
  end
end

RSpec.configure do |config|
  config.include RateLimitHelpers, type: :request
end
