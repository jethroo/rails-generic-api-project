module ApiKeys
  # Creates a key for a client. The plaintext token is only available in the result.
  class Issue
    Result = Data.define(:key, :token)

    def self.call(client:, expires_at: nil) = new(client, expires_at).call

    def initialize(client, expires_at)
      @client = client
      @expires_at = expires_at
    end

    def call
      token = "#{ApiKey::TOKEN_PREFIX}#{SecureRandom.urlsafe_base64(32)}"
      key = @client.api_keys.create!(
        token_digest: ApiKey.digest(token),
        token_prefix: token[0, ApiKey::DISPLAY_PREFIX_LENGTH],
        expires_at: @expires_at
      )
      Result.new(key: key, token: token)
    end
  end
end
