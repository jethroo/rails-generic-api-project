require "rails_helper"

RSpec.describe "Authentication", type: :request do
  let(:client) { create(:api_client) }
  let(:issued) { ApiKeys::Issue.call(client: client) }

  def get_me(authorization)
    get "/api/v1/me", headers: { "Authorization" => authorization }.compact
  end

  it "accepts a valid key" do
    get_me("Bearer #{issued.token}")

    expect(response).to have_http_status(:ok)
  end

  it "accepts the Bearer scheme case-insensitively" do
    get_me("bearer #{issued.token}")

    expect(response).to have_http_status(:ok)
  end

  it "rejects a request without credentials" do
    get_me(nil)

    expect(response).to have_http_status(:unauthorized)
    expect(response.headers["WWW-Authenticate"]).to eq('Bearer realm="api"')
  end

  it "rejects other schemes" do
    get_me("Basic #{issued.token}")

    expect(response).to have_http_status(:unauthorized)
  end

  it "rejects an unknown token" do
    get_me("Bearer hdk_does-not-exist")

    expect(response).to have_http_status(:unauthorized)
  end

  it "rejects the token in the query string" do
    get "/api/v1/me", params: { access_token: issued.token }

    expect(response).to have_http_status(:unauthorized)
  end

  it "rejects a revoked key immediately" do
    token = issued.token
    get_me("Bearer #{token}")
    expect(response).to have_http_status(:ok)

    issued.key.revoke!
    get_me("Bearer #{token}")

    expect(response).to have_http_status(:unauthorized)
  end

  it "rejects an expired key" do
    expired = ApiKeys::Issue.call(client: client, expires_at: 1.minute.ago)

    get_me("Bearer #{expired.token}")

    expect(response).to have_http_status(:unauthorized)
  end

  it "rejects all keys of a disabled client" do
    token = issued.token
    client.disable!

    get_me("Bearer #{token}")

    expect(response).to have_http_status(:unauthorized)
  end

  it "never reveals why a credential was rejected" do
    get_me("Bearer hdk_does-not-exist")
    unknown = response.parsed_body

    issued.key.revoke!
    get_me("Bearer #{issued.token}")

    expect(response.parsed_body).to eq(unknown)
  end
end
