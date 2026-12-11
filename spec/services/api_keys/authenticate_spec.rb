require "rails_helper"

RSpec.describe ApiKeys::Authenticate do
  let(:client) { create(:api_client) }
  let(:issued) { ApiKeys::Issue.call(client: client) }

  it "resolves a valid token to its key and client" do
    key = described_class.call(issued.token)

    expect(key).to eq(issued.key)
    expect(key.api_client).to eq(client)
  end

  it "returns nil for blank, unknown, revoked, expired or disabled-client tokens" do
    expired = ApiKeys::Issue.call(client: client, expires_at: 1.second.ago)
    revoked = ApiKeys::Issue.call(client: client).tap { |r| r.key.revoke! }
    disabled = ApiKeys::Issue.call(client: create(:api_client)).tap { |r| r.key.api_client.disable! }

    [ nil, "", "hdk_unknown", expired.token, revoked.token, disabled.token ].each do |token|
      expect(described_class.call(token)).to be_nil
    end
  end

  describe "last_used_at" do
    it "is set on first use and not rewritten within the touch interval" do
      described_class.call(issued.token)
      first = issued.key.reload.last_used_at
      expect(first).to be_present

      travel_to(30.seconds.from_now) { described_class.call(issued.token) }
      expect(issued.key.reload.last_used_at).to eq(first)

      travel_to(2.minutes.from_now) { described_class.call(issued.token) }
      expect(issued.key.reload.last_used_at).to be > first
    end
  end
end
