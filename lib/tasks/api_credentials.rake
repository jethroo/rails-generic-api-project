# Backend-only credential management (there is deliberately no HTTP admin API).
#   NAME=billing SCOPES=widgets:read,widgets:write bin/rails api_clients:create
#   CLIENT=billing [EXPIRES_AT=2027-01-01T00:00:00Z] bin/rails api_keys:issue   # prints the token ONCE
#   CLIENT=billing bin/rails api_keys:list
#   ID=42 bin/rails api_keys:revoke
#   NAME=billing SCOPES=widgets:read bin/rails api_clients:scopes               # replaces the whole list, effective on the next request
#   bin/rails api_clients:list
#   NAME=billing bin/rails api_clients:disable                                   # rejects all its keys
namespace :api_clients do
  desc "Create a client: NAME=... [SCOPES=a,b]"
  task create: :environment do
    client = ApiClient.create!(name: ENV.fetch("NAME"), scopes: ENV.fetch("SCOPES", "").split(",").map(&:strip).compact_blank)
    puts "Created client #{client.name} (id #{client.id}) scopes=#{client.scopes.inspect}"
    puts "It has no credential yet. Issue a key (shown once): CLIENT=#{client.name} bin/rails api_keys:issue"
  end

  desc "Replace a client's scopes (empty SCOPES= clears them): NAME=... SCOPES=a,b"
  task scopes: :environment do
    client = ApiClient.find_by!(name: ENV.fetch("NAME"))
    before = client.scopes
    client.update!(scopes: ENV.fetch("SCOPES").split(",").map(&:strip).compact_blank)
    puts "#{client.name}: #{before.inspect} -> #{client.scopes.inspect}"
  end

  desc "List clients with state, scopes and active key count"
  task list: :environment do
    ApiClient.order(:id).each do |client|
      state = client.disabled? ? "disabled" : "active"
      puts [ client.id, client.name, state, "scopes=#{client.scopes.join(',').presence || '-'}",
             "active_keys=#{client.api_keys.usable.count}" ].join("\t")
    end
  end

  desc "Disable a client and thereby all its keys: NAME=..."
  task disable: :environment do
    client = ApiClient.find_by!(name: ENV.fetch("NAME"))
    client.disable!
    puts "Disabled client #{client.name}"
  end
end

namespace :api_keys do
  desc "Issue a key: CLIENT=name [EXPIRES_AT=iso8601]. The token is shown once."
  task issue: :environment do
    client = ApiClient.active.find_by!(name: ENV.fetch("CLIENT"))
    result = ApiKeys::Issue.call(client: client, expires_at: ENV["EXPIRES_AT"]&.then { |value| Time.iso8601(value) })
    puts "Key id #{result.key.id} for #{client.name}. Store this token now, it cannot be shown again:"
    puts result.token
  end

  desc "List keys: CLIENT=name"
  task list: :environment do
    ApiClient.find_by!(name: ENV.fetch("CLIENT")).api_keys.order(:id).each do |key|
      state = if key.revoked? then "revoked" elsif key.expired? then "expired" else "active" end
      puts [ key.id, key.token_prefix, state, "last_used=#{key.last_used_at&.iso8601 || '-'}" ].join("\t")
    end
  end

  desc "Revoke a key immediately: ID=..."
  task revoke: :environment do
    key = ApiKey.find(ENV.fetch("ID"))
    key.revoke!
    puts "Revoked key #{key.id} (#{key.token_prefix})"
  end
end
