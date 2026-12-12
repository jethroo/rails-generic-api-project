# Append-only trail of what happened to a payment. api_client is denormalised so reads are scoped by client directly.
class PaymentLog < ApplicationRecord
  EVENTS = %w[attempt_started provider_succeeded provider_declined provider_error replayed].freeze

  belongs_to :payment
  belongs_to :api_client

  validates :event, inclusion: { in: EVENTS }

  def readonly? = persisted? || super
end
