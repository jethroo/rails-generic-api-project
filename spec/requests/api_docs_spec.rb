require "rails_helper"

RSpec.describe "Served OpenAPI document" do
  def servers_for(host)
    get "/api-docs/v1/swagger.yaml", headers: { "HOST" => host }
    YAML.safe_load(response.body)["servers"]
  end

  it "points at plain http on localhost, keeping the port" do
    expect(servers_for("localhost:3000")).to eq([ { "url" => "http://localhost:3000" } ])
  end

  it "points at plain http on 127.0.0.1" do
    expect(servers_for("127.0.0.1:3000")).to eq([ { "url" => "http://127.0.0.1:3000" } ])
  end

  it "keeps the committed https server on other hosts" do
    expect(servers_for("api.example.org").first["url"]).to start_with("https://")
  end
end
