require "rails_helper"

RSpec.describe Payments::Create do
  let(:client) { create(:api_client, scopes: %w[payments:write]) }
  let(:attributes) { { amount: 2_500, currency: "EUR", payment_method: "tok_visa", description: "Order 42" } }
  let(:provider) { PaymentProviders::Mock.new }

  def call(key: "key-1", attrs: attributes, as: client)
    described_class.call(client: as, idempotency_key: key, attributes: attrs, provider: provider)
  end

  def events(payment) = payment.payment_logs.order(:id).pluck(:event)

  describe "a first successful request" do
    it "creates a succeeded payment with the stored response", :aggregate_failures do
      result = call

      expect(result.outcome).to eq(:created)
      expect(result.payment).to have_attributes(
        status: "succeeded", amount: 2_500, currency: "EUR", idempotency_key: "key-1", attempts: 1,
        api_client: client, response_status: 201
      )
      expect(result.payment.provider_reference).to match(/\Amock_/)
      expect(result.payment.response_body).to include("id" => result.payment.id.to_s, "status" => "succeeded")
    end

    it "logs the attempt and the provider outcome, scoped to the client" do
      payment = call.payment

      expect(events(payment)).to eq(%w[attempt_started provider_succeeded])
      expect(payment.payment_logs.pluck(:api_client_id).uniq).to eq([ client.id ])
    end
  end

  describe "invalid parameters" do
    it "reports validation errors without persisting anything or consuming the key" do
      result = call(attrs: attributes.merge(currency: "JPY", amount: 0))

      expect(result.outcome).to eq(:invalid)
      expect(result.payment.errors.attribute_names).to contain_exactly(:currency, :amount)
      expect([ Payment.count, PaymentLog.count ]).to eq([ 0, 0 ])
    end
  end

  describe "the same key again" do
    it "replays the stored response of a successful payment without calling the provider again", :aggregate_failures do
      first = call
      allow(provider).to receive(:call)

      second = call

      expect(second).to have_attributes(outcome: :replayed, payment: first.payment, response_status: 201)
      expect(second.response_body).to eq(first.payment.reload.response_body)
      expect(provider).not_to have_received(:call)
      expect(events(first.payment)).to eq(%w[attempt_started provider_succeeded replayed])
    end

    it "still replays 23 hours later" do
      call

      travel(23.hours) { expect(call.outcome).to eq(:replayed) }
    end

    it "treats the key as new after 24 hours and releases it from the old payment", :aggregate_failures do
      old = call.payment

      travel(24.hours + 1.minute) do
        result = call

        expect(result.outcome).to eq(:created)
        expect(result.payment).not_to eq(old)
        expect(old.reload.idempotency_key).to be_nil
        expect(Payment.where(idempotency_key: "key-1")).to contain_exactly(result.payment)
      end
    end

    it "rejects different parameters with :key_reuse and does nothing" do
      first = call
      allow(provider).to receive(:call)

      result = call(attrs: attributes.merge(amount: 9_999))

      expect(result).to have_attributes(outcome: :key_reuse, payment: first.payment)
      expect(provider).not_to have_received(:call)
      expect(first.payment.reload.amount).to eq(2_500)
    end

    it "answers :in_progress while the first request is still being processed" do
      nested = nil
      slow = instance_double(PaymentProviders::Mock)
      allow(slow).to receive(:call) do
        nested = described_class.call(client: client, idempotency_key: "key-1", attributes: attributes, provider: slow)
        PaymentProviders::Mock.new.call(build(:payment))
      end

      outer = described_class.call(client: client, idempotency_key: "key-1", attributes: attributes, provider: slow)

      expect(nested.outcome).to eq(:in_progress)
      expect(outer.outcome).to eq(:created)
      expect(slow).to have_received(:call).once
    end

    it "takes over an abandoned claim (older than 60 seconds)" do
      payment = call.payment
      payment.update_columns(status: "processing", locked_at: 2.minutes.ago, response_status: nil, response_body: nil)

      result = call

      expect(result).to have_attributes(outcome: :created, payment: payment)
      expect(payment.reload).to have_attributes(status: "succeeded", attempts: 2)
    end
  end

  describe "failed attempts are not cached" do
    let(:declined) { PaymentProviders::Result.new(status: :declined, reference: nil, code: "card_declined") }
    let(:approved) { PaymentProviders::Result.new(status: :approved, reference: "mock_1", code: nil) }

    it "records a decline, stores no response, and allows a retry with the same key and parameters", :aggregate_failures do
      allow(provider).to receive(:call).and_return(declined, approved)

      first = call
      second = call

      expect(first).to have_attributes(outcome: :declined, response_status: nil)
      expect(first.payment.reload).to have_attributes(status: "succeeded", attempts: 2) # same row, retried
      expect(second.outcome).to eq(:created)
      expect(second.payment).to eq(first.payment)
      expect(events(first.payment)).to eq(%w[attempt_started provider_declined attempt_started provider_succeeded])
    end

    it "marks the payment failed after a decline" do
      result = call(attrs: attributes.merge(payment_method: "tok_decline"))

      expect(result.payment.reload).to have_attributes(status: "failed", provider_reference: nil, response_body: nil)
    end

    it "turns a provider exception into :provider_error and logs the class only" do
      allow(provider).to receive(:call).and_raise(Timeout::Error, "secret internal detail")

      result = call

      expect(result.outcome).to eq(:provider_error)
      expect(result.payment.reload.status).to eq("failed")
      log = result.payment.payment_logs.find_by(event: "provider_error")
      expect(log.detail).to eq("code" => "Timeout::Error")
    end

    it "treats tok_error as :provider_error" do
      expect(call(attrs: attributes.merge(payment_method: "tok_error")).outcome).to eq(:provider_error)
    end
  end

  describe "client isolation" do
    it "keeps the same key of two clients apart" do
      other = create(:api_client, scopes: %w[payments:write])

      mine = call
      theirs = call(as: other)

      expect(theirs.outcome).to eq(:created)
      expect(theirs.payment).not_to eq(mine.payment)
      expect(theirs.payment.payment_logs.pluck(:api_client_id).uniq).to eq([ other.id ])
    end
  end
end
