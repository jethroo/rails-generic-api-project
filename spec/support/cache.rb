# Rate limits and the health cache live in Rails.cache (an in-memory store in test): start every example clean.
RSpec.configure do |config|
  config.before { Rails.cache.clear }
end
