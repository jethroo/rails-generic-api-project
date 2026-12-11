require "rails_helper"

RSpec.describe ApplicationPolicy do
  subject(:policy) { described_class.new(build(:api_client), :anything) }

  it "denies every action by default" do
    expect([ policy.index?, policy.show?, policy.create?, policy.update?, policy.destroy? ]).to all(be false)
  end
end
