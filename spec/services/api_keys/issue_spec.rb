require "rails_helper"

RSpec.describe ApiKeys::Issue do
  let(:client) { create(:api_client) }

  it "returns a prefixed plaintext token" do
    result = described_class.call(client: client)

    expect(result.token).to start_with("hdk_")
    expect(result.key.token_prefix).to eq(result.token[0, 12])
  end

  it "stores only the digest, never the plaintext" do
    result = described_class.call(client: client)

    expect(result.key.token_digest).to eq(ApiKey.digest(result.token))
    expect(result.key.attributes.values.map(&:to_s)).not_to include(result.token)
  end

  it "issues distinct tokens" do
    tokens = Array.new(3) { described_class.call(client: client).token }

    expect(tokens.uniq.size).to eq(3)
  end

  it "supports an expiry" do
    result = described_class.call(client: client, expires_at: 1.day.from_now)

    expect(result.key.expires_at).to be_within(5.seconds).of(1.day.from_now)
  end
end
