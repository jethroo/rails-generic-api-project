module ApiKeys
  # Resolves a presented bearer token to a usable ApiKey (not revoked, not expired, client
  # not disabled) or nil. Looked up on every request, so revocation takes effect immediately.
  class Authenticate
    TOUCH_INTERVAL = 1.minute

    def self.call(token) = new(token).call

    def initialize(token)
      @token = token
    end

    def call
      return if @token.blank?

      key = ApiKey.usable.joins(:api_client).merge(ApiClient.active)
                  .includes(:api_client).find_by(token_digest: ApiKey.digest(@token))
      touch(key) if key
      key
    end

    private

    # At most one write per key and interval, not one per request.
    def touch(key)
      return if key.last_used_at && key.last_used_at > TOUCH_INTERVAL.ago

      key.update_columns(last_used_at: Time.current)
    end
  end
end
