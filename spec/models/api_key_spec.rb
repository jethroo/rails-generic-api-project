require "rails_helper"

RSpec.describe ApiKey do
  describe ".usable" do
    it "excludes revoked and expired keys" do
      active = create(:api_key)
      forever = create(:api_key, expires_at: 1.day.from_now)
      create(:api_key, revoked_at: 1.minute.ago)
      create(:api_key, expires_at: 1.minute.ago)

      expect(described_class.usable).to contain_exactly(active, forever)
    end
  end

  describe "#revoke!" do
    it "is idempotent" do
      key = create(:api_key)

      key.revoke!
      first = key.revoked_at
      key.revoke!

      expect(key.revoked_at).to eq(first)
      expect(key).not_to be_usable
    end
  end

  it "enforces a unique digest in the database" do
    existing = create(:api_key)

    expect { create(:api_key, token_digest: existing.token_digest) }.to raise_error(ActiveRecord::RecordNotUnique)
  end
end
