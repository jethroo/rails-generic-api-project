module AuthenticationHelpers
  # "Bearer <token>" for a freshly issued key of the given client, for request specs.
  def auth_header_for(client, **options)
    "Bearer #{ApiKeys::Issue.call(client: client, **options).token}"
  end
end

RSpec.configure do |config|
  config.include AuthenticationHelpers, type: :request
end
