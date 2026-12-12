module Payments
  # Sends a payment to the provider exactly once per idempotency key, see "Idempotency" in docs/api_conventions.md.
  #
  # The key is claimed by inserting the payment row first (unique index on client + key), so concurrent requests with
  # the same key cannot both reach the provider. Outcomes:
  #   :created :replayed :declined :provider_error  - a response to give the caller
  #   :invalid :key_reuse :in_progress              - the request cannot be served
  class Create
    KEY_TTL = 24.hours       # a key is replayable this long after the payment was created, then it is released
    CLAIM_TIMEOUT = 60.seconds # a "processing" claim older than this is treated as abandoned and may be retaken
    ATTRIBUTES = %i[amount currency payment_method description].freeze

    Result = Data.define(:outcome, :payment, :response_status, :response_body) do
      def initialize(outcome:, payment:, response_status: nil, response_body: nil) = super
    end

    def self.call(...) = new(...).call

    # Identifies "the same request": same key + different fingerprint is a client error.
    def self.fingerprint(payment)
      Digest::SHA256.hexdigest([ payment.amount, payment.currency, payment.payment_method, payment.description.to_s ].to_json)
    end

    def initialize(client:, idempotency_key:, attributes:, provider: PaymentProviders::Mock.new)
      @client = client
      @key = idempotency_key
      @attributes = attributes.to_h.symbolize_keys.slice(*ATTRIBUTES)
      @provider = provider
    end

    def call
      candidate = Payment.new(@attributes.merge(api_client: @client))
      return Result.new(outcome: :invalid, payment: candidate) unless candidate.valid?

      payment, state = claim(candidate)
      case state
      when :claimed then attempt(payment)
      when :replay then replay(payment)
      else Result.new(outcome: state, payment: payment)
      end
    end

    private

    # -> [payment, :claimed | :replay | :in_progress | :key_reuse]
    def claim(candidate)
      2.times do
        existing = @client.payments.find_by(idempotency_key: @key)
        existing = nil if existing && release_if_expired(existing)
        return resume(existing, candidate) if existing

        begin
          return [ insert_claim(candidate), :claimed ]
        rescue ActiveRecord::RecordNotUnique
          next # another request claimed the key first: look again
        end
      end
      [ candidate, :in_progress ]
    end

    def release_if_expired(existing)
      return false if existing.created_at > KEY_TTL.ago

      Payment.where(id: existing.id, idempotency_key: @key).update_all(idempotency_key: nil)
      true
    end

    def insert_claim(candidate)
      candidate.assign_attributes(idempotency_key: @key, request_fingerprint: self.class.fingerprint(candidate),
                                  status: "processing", locked_at: Time.current, attempts: 1)
      candidate.save!
      candidate
    end

    def resume(existing, candidate)
      return [ existing, :key_reuse ] unless existing.request_fingerprint == self.class.fingerprint(candidate)
      return [ existing, :replay ] if existing.succeeded?
      return [ existing, :in_progress ] if existing.processing? && existing.locked_at > CLAIM_TIMEOUT.ago

      retake(existing)
    end

    # Retry of a failed (or abandoned) attempt. The conditional update lets exactly one request win.
    def retake(existing)
      now = Time.current
      won = Payment.where(id: existing.id, status: existing.status, locked_at: existing.locked_at)
                   .update_all([ "status = 'processing', locked_at = ?, updated_at = ?, attempts = attempts + 1", now, now ])
      return [ existing, :in_progress ] unless won == 1

      [ existing.reload, :claimed ]
    end

    def attempt(payment)
      log(payment, "attempt_started")
      result = charge(payment)

      case result.status
      when :approved then succeed(payment, result)
      when :declined then fail_attempt(payment, result, outcome: :declined, event: "provider_declined")
      else fail_attempt(payment, result, outcome: :provider_error, event: "provider_error")
      end
    end

    # The provider is called outside any transaction. An exception is logged by class only, never its message.
    def charge(payment)
      @provider.call(payment)
    rescue StandardError => e
      PaymentProviders::Result.new(status: :error, reference: nil, code: e.class.name)
    end

    def succeed(payment, result)
      payment.assign_attributes(status: "succeeded", provider_reference: result.reference, locked_at: nil, response_status: 201)
      payment.response_body = PaymentSerializer.call(payment).deep_stringify_keys
      Payment.transaction do
        payment.save!
        log(payment, "provider_succeeded", reference: result.reference)
      end
      Result.new(outcome: :created, payment: payment, response_status: 201, response_body: payment.response_body)
    end

    def fail_attempt(payment, result, outcome:, event:)
      Payment.transaction do
        payment.update!(status: "failed", locked_at: nil)
        log(payment, event, code: result.code)
      end
      Result.new(outcome: outcome, payment: payment)
    end

    def replay(payment)
      log(payment, "replayed")
      Result.new(outcome: :replayed, payment: payment, response_status: payment.response_status,
                 response_body: payment.response_body)
    end

    def log(payment, event, **detail)
      PaymentLog.create!(payment: payment, api_client: @client, event: event, attempt: payment.attempts, detail: detail)
    end
  end
end
