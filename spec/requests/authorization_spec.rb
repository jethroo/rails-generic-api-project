require "rails_helper"

# Exercises the deny-by-default wiring of ApplicationController with throwaway controllers,
# since no real endpoint can currently be denied (/me is always allowed for oneself).
RSpec.describe "Authorization", type: :request do
  let(:client) { create(:api_client, scopes: %w[widgets:read]) }
  let(:headers) { { "Authorization" => auth_header_for(client) } }

  before do
    stub_const("ProbePolicy", Class.new(ApplicationPolicy) { def show? = client.scope?("widgets:write") })
    stub_const("ProbeController", Class.new(ApplicationController) do
      def show
        authorize :probe, policy_class: ProbePolicy
        render json: { ok: true }
      end

      def forgotten
        render json: { ok: true }
      end
    end)
  end

  around do |example|
    with_routing do |set|
      set.draw do
        get "/probe" => "probe#show"
        get "/forgotten" => "probe#forgotten"
      end
      example.run
    end
  end

  it "answers 403 with the error shape when the policy denies" do
    get "/probe", headers: headers

    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body).to eq("error" => { "code" => "forbidden",
                                                   "message" => "You are not allowed to perform this action" })
  end

  it "allows the action when the policy permits" do
    client.update!(scopes: %w[widgets:write])

    get "/probe", headers: headers

    expect(response).to have_http_status(:ok)
  end

  it "authenticates before authorizing" do
    get "/probe"

    expect(response).to have_http_status(:unauthorized)
  end

  it "fails loudly when an action forgets to authorize" do
    expect { get "/forgotten", headers: headers }.to raise_error(Pundit::AuthorizationNotPerformedError)
  end
end
