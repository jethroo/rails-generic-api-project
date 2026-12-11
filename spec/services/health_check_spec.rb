require "rails_helper"

RSpec.describe HealthCheck do
  describe ".call" do
    it "reports ok when database and redis respond" do
      result = described_class.call

      expect(result).to be_healthy
      expect(result.checks).to eq(database: "ok", redis: "ok")
    end

    it "reports the database as error when the query fails" do
      allow(ActiveRecord::Base.connection_pool).to receive(:with_connection).and_raise(PG::ConnectionBad)

      result = described_class.call

      expect(result).not_to be_healthy
      expect(result.checks).to eq(database: "error", redis: "ok")
    end
  end
end
