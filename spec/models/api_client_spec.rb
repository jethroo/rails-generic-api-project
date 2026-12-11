require "rails_helper"

RSpec.describe ApiClient do
  subject { build(:api_client) }

  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_uniqueness_of(:name) }

  describe "#scope?" do
    it "is true only for granted scopes" do
      client = build(:api_client, scopes: %w[widgets:read])

      expect(client.scope?("widgets:read")).to be true
      expect(client.scope?(:"widgets:read")).to be true
      expect(client.scope?("widgets:write")).to be false
    end

    it "grants nothing by default" do
      expect(described_class.new.scopes).to eq([])
    end
  end

  describe "#disable!" do
    it "sets disabled_at once and removes the client from .active" do
      client = create(:api_client)

      client.disable!
      first = client.disabled_at
      client.disable!

      expect(client.disabled_at).to eq(first)
      expect(described_class.active).not_to include(client)
    end
  end
end
