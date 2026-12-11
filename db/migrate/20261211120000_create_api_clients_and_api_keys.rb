class CreateApiClientsAndApiKeys < ActiveRecord::Migration[8.1]
  def change
    create_table :api_clients do |t|
      t.string :name, null: false
      t.text :scopes, array: true, null: false, default: []
      t.datetime :disabled_at

      t.timestamps
    end
    add_index :api_clients, :name, unique: true

    create_table :api_keys do |t|
      t.references :api_client, null: false, foreign_key: true
      t.string :token_digest, null: false
      t.string :token_prefix, null: false
      t.datetime :expires_at
      t.datetime :revoked_at
      t.datetime :last_used_at

      t.timestamps
    end
    add_index :api_keys, :token_digest, unique: true
  end
end
