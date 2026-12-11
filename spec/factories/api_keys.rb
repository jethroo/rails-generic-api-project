FactoryBot.define do
  factory :api_key do
    api_client
    token_digest { ApiKey.digest(SecureRandom.hex(16)) }
    token_prefix { "hdk_test0000" }
  end
end
