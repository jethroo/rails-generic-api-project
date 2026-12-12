require "rails_helper"

RSpec.describe PaymentPolicy do
  let(:reader) { create(:api_client, scopes: %w[payments:read]) }
  let(:writer) { create(:api_client, scopes: %w[payments:write]) }
  let(:payment) { create(:payment, api_client: reader) }

  it "lets only payments:write create" do
    expect(described_class.new(writer, Payment).create?).to be true
    expect(described_class.new(reader, Payment).create?).to be false
  end

  it "lets only payments:read list and show", :aggregate_failures do
    expect(described_class.new(reader, Payment).index?).to be true
    expect(described_class.new(reader, payment).show?).to be true
    expect(described_class.new(writer, Payment).index?).to be false
    expect(described_class.new(writer, payment).show?).to be false
  end

  it "does not show another client's payment even with the scope" do
    other = create(:api_client, scopes: %w[payments:read])

    expect(described_class.new(other, payment).show?).to be false
  end

  it "denies update and destroy" do
    policy = described_class.new(reader, payment)

    expect([ policy.update?, policy.destroy? ]).to all(be false)
  end

  describe "Scope" do
    it "resolves only the client's own payments" do
      mine = create(:payment, api_client: reader)
      create(:payment)

      expect(described_class::Scope.new(reader, Payment).resolve).to contain_exactly(mine)
    end
  end
end
