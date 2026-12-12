# A payment sent to the payment provider on behalf of one ApiClient. The row doubles as the idempotency record:
# (api_client, idempotency_key) is unique while the key is alive (24h), see Payments::Create.
class Payment < ApplicationRecord
  CURRENCIES = %w[EUR USD GBP].freeze
  STATUSES = %w[processing succeeded failed].freeze
  MAX_AMOUNT = 10_000_000_000 # minor units

  belongs_to :api_client
  has_many :payment_logs, dependent: nil

  enum :status, STATUSES.index_with(&:itself), validate: true

  validates :amount, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: MAX_AMOUNT }
  validates :currency, inclusion: { in: CURRENCIES }
  validates :payment_method, presence: true
  validates :description, length: { maximum: 255 }
  validates :idempotency_key, length: { maximum: 255 }
end
