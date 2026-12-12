require "rails_helper"

RSpec.describe PaymentProviders::Mock do
  def charge(payment_method)
    described_class.new.call(build(:payment, payment_method: payment_method))
  end

  it "approves any ordinary token with a generated reference" do
    result = charge("tok_visa")

    expect(result.status).to eq(:approved)
    expect(result.reference).to match(/\Amock_\h{16}\z/)
  end

  it "declines tok_decline" do
    result = charge("tok_decline")

    expect(result).to have_attributes(status: :declined, code: "card_declined", reference: nil)
  end

  it "reports a provider failure for tok_error" do
    expect(charge("tok_error")).to have_attributes(status: :error, code: "provider_unavailable")
  end

  it "makes no network call" do
    charge("tok_visa")

    expect(WebMock).not_to have_requested(:any, /.*/)
  end
end
