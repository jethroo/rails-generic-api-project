require "rails_helper"

RSpec.describe PaymentLogPolicy do
  let(:reader) { create(:api_client, scopes: %w[payments:read]) }

  it "lets only payments:read list logs" do
    expect(described_class.new(reader, PaymentLog).index?).to be true
    expect(described_class.new(create(:api_client, scopes: %w[payments:write]), PaymentLog).index?).to be false
  end

  it "denies everything else" do
    policy = described_class.new(reader, PaymentLog)

    expect([ policy.show?, policy.create?, policy.update?, policy.destroy? ]).to all(be false)
  end

  describe "Scope" do
    it "resolves only the client's own logs" do
      mine = create(:payment_log, api_client: reader, payment: create(:payment, api_client: reader))
      create(:payment_log)

      expect(described_class::Scope.new(reader, PaymentLog).resolve).to contain_exactly(mine)
    end
  end
end
