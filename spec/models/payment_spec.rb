require "rails_helper"

RSpec.describe Payment do
  subject { build(:payment) }

  it { is_expected.to belong_to(:api_client) }
  it { is_expected.to validate_presence_of(:payment_method) }
  it { is_expected.to validate_length_of(:description).is_at_most(255) }
  it { is_expected.to validate_numericality_of(:amount).only_integer.is_greater_than(0).is_less_than_or_equal_to(described_class::MAX_AMOUNT) }

  it "accepts only EUR, USD and GBP", :aggregate_failures do
    expect(described_class::CURRENCIES).to eq(%w[EUR USD GBP])
    expect(build(:payment, currency: "EUR")).to be_valid
    expect(build(:payment, currency: "JPY")).not_to be_valid
    expect(build(:payment, currency: "eur")).not_to be_valid
  end

  it "rejects an unknown status" do
    expect(build(:payment, status: "refunded")).not_to be_valid
  end

  it "keeps an idempotency key unique per client, but not across clients" do
    existing = create(:payment, idempotency_key: "abc")

    expect(build(:payment, api_client: existing.api_client, idempotency_key: "abc")).to be_invalid_at_database
    expect(build(:payment, idempotency_key: "abc")).to be_valid
  end

  it "allows many payments with a released (nil) key for one client" do
    client = create(:api_client)
    create(:payment, api_client: client, idempotency_key: nil)

    expect { create(:payment, api_client: client, idempotency_key: nil) }.not_to raise_error
  end
end
