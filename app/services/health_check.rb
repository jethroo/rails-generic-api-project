# Probes the backing services the API needs to serve traffic.
# Failure details are logged, never returned to the caller.
class HealthCheck
  Result = Data.define(:checks) do
    def healthy? = checks.values.all?("ok")
    def status = healthy? ? "ok" : "unavailable"
  end

  def self.call = new.call

  def call
    Result.new(checks: { database: probe(:database) { database }, redis: probe(:redis) { redis } })
  end

  private

  def database
    ActiveRecord::Base.connection_pool.with_connection { |connection| connection.select_value("SELECT 1") }
  end

  def redis
    Sidekiq.redis { |connection| connection.call("PING") }
  end

  def probe(name)
    yield
    "ok"
  rescue StandardError => e
    Rails.logger.warn("health check #{name} failed: #{e.class}")
    "error"
  end
end
