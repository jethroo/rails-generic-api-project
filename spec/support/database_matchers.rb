# Passes when saving the record violates a database constraint (as opposed to a model validation).
RSpec::Matchers.define :be_invalid_at_database do
  match do |record|
    record.save(validate: false)
    false
  rescue ActiveRecord::StatementInvalid
    true
  end

  failure_message { |record| "expected saving #{record.class} to violate a database constraint" }
end
