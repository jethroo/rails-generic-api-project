redis_config = { url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0") }

Sidekiq.configure_server { |config| config.redis = redis_config }
Sidekiq.configure_client { |config| config.redis = redis_config }

# Keep the test output clean: Sidekiq logs an INFO line when it first connects to Redis (e.g. from the health check).
Sidekiq.logger.level = Logger::WARN if Rails.env.test?
