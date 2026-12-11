Rswag::Api.configure do |c|
  # Specify a root folder where Swagger JSON files are located
  # This is used by the Swagger middleware to serve requests for API descriptions
  # NOTE: If you're using rswag-specs to generate Swagger, you'll need to ensure
  # that it's configured to generate files in the same folder
  c.openapi_root = Rails.root.to_s + "/swagger"

  # The committed spec lists an https server placeholder. When the docs are served from
  # localhost, point "Try it out" at the same origin over plain http instead, so local
  # testing works without TLS. Other hosts get the committed spec unchanged.
  c.swagger_filter = lambda do |swagger, env|
    request = Rack::Request.new(env)
    if %w[localhost 127.0.0.1 [::1]].include?(request.host)
      swagger["servers"] = [ { "url" => "http://#{request.host_with_port}" } ]
    end
  end
end
