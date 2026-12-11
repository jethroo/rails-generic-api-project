# A revocable bearer credential for an ApiClient. Only the SHA-256 digest is stored; the
# plaintext token is returned once by ApiKeys::Issue. Tokens are high-entropy random
# strings, so a fast hash is sufficient (no password-style stretching needed).
class ApiKey < ApplicationRecord
  TOKEN_PREFIX = "hdk_".freeze
  DISPLAY_PREFIX_LENGTH = 12

  belongs_to :api_client

  validates :token_digest, :token_prefix, presence: true

  scope :usable, -> { where(revoked_at: nil).where("expires_at IS NULL OR expires_at > ?", Time.current) }

  def self.digest(token) = Digest::SHA256.hexdigest(token)

  def revoked? = revoked_at.present?

  def expired? = expires_at.present? && expires_at <= Time.current

  def usable? = !revoked? && !expired?

  def revoke!
    update!(revoked_at: Time.current) unless revoked?
  end
end
