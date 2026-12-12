require "rails_helper"

RSpec.describe PaymentLog do
  it { is_expected.to belong_to(:payment) }
  it { is_expected.to belong_to(:api_client) }
  it { is_expected.to validate_inclusion_of(:event).in_array(described_class::EVENTS) }

  it "is append-only" do
    log = create(:payment_log)

    expect { log.update!(event: "provider_succeeded") }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { log.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end
end
