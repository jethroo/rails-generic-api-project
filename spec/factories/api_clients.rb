FactoryBot.define do
  factory :api_client do
    sequence(:name) { |n| "service-#{n}" }
    scopes { [] }
  end
end
