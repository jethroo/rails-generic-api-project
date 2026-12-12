# A calling service (the principal behind every authenticated request).
# Scopes are the permissions policies check, e.g. "widgets:read".
class ApiClient < ApplicationRecord
  has_many :api_keys, dependent: :destroy
  has_many :payments, dependent: :restrict_with_exception

  validates :name, presence: true, uniqueness: true

  scope :active, -> { where(disabled_at: nil) }

  def disabled? = disabled_at.present?

  def scope?(scope) = scopes.include?(scope.to_s)

  # Disabling a client rejects all of its keys immediately.
  def disable!
    update!(disabled_at: Time.current) unless disabled?
  end
end
