require "rails_helper"

RSpec.describe ApiClientPolicy do
  let(:client) { create(:api_client) }

  it "lets a client read itself" do
    expect(described_class.new(client, client).show?).to be true
  end

  it "does not let a client read another one" do
    expect(described_class.new(client, create(:api_client)).show?).to be false
  end

  it "denies writes" do
    policy = described_class.new(client, client)

    expect([ policy.create?, policy.update?, policy.destroy? ]).to all(be false)
  end
end
