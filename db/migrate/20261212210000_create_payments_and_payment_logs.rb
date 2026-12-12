class CreatePaymentsAndPaymentLogs < ActiveRecord::Migration[8.1]
  def change
    create_table :payments do |t|
      t.references :api_client, null: false, foreign_key: true, index: false
      # Nulled once the key has expired (24h), which frees it for reuse while the payment stays as a record.
      t.string :idempotency_key, limit: 255
      t.string :request_fingerprint, null: false
      t.string :status, null: false, default: "processing"
      t.bigint :amount, null: false # minor units (cents)
      t.string :currency, null: false, limit: 3
      t.string :payment_method, null: false # opaque provider token, never card data
      t.string :description
      t.string :provider_reference
      t.integer :response_status # stored response, replayed for the same idempotency key after a success
      t.jsonb :response_body
      t.integer :attempts, null: false, default: 0
      t.datetime :locked_at # claim time of the running attempt; an old claim counts as abandoned

      t.timestamps

      t.check_constraint "amount > 0", name: "payments_amount_positive"
      t.check_constraint "status IN ('processing', 'succeeded', 'failed')", name: "payments_status_valid"
    end
    add_index :payments, %i[api_client_id idempotency_key], unique: true,
              where: "idempotency_key IS NOT NULL", name: "index_payments_on_client_and_idempotency_key"
    add_index :payments, %i[api_client_id created_at id], name: "index_payments_on_client_and_created_at"

    # Append-only trail of what happened to a payment (no updated_at). api_client_id is denormalised on purpose:
    # every read is scoped by client with a single indexed condition.
    create_table :payment_logs do |t|
      t.references :payment, null: false, foreign_key: true, index: false
      t.references :api_client, null: false, foreign_key: true, index: false
      t.string :event, null: false
      t.integer :attempt, null: false
      t.jsonb :detail, null: false, default: {}
      t.datetime :created_at, null: false
    end
    add_index :payment_logs, %i[payment_id created_at id]
    add_index :payment_logs, %i[api_client_id created_at]
  end
end
