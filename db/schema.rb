# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_12_210000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "api_clients", force: :cascade do |t|
    t.string "name", null: false
    t.text "scopes", default: [], null: false, array: true
    t.datetime "disabled_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_api_clients_on_name", unique: true
  end

  create_table "api_keys", force: :cascade do |t|
    t.bigint "api_client_id", null: false
    t.string "token_digest", null: false
    t.string "token_prefix", null: false
    t.datetime "expires_at"
    t.datetime "revoked_at"
    t.datetime "last_used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["api_client_id"], name: "index_api_keys_on_api_client_id"
    t.index ["token_digest"], name: "index_api_keys_on_token_digest", unique: true
  end

  create_table "payment_logs", force: :cascade do |t|
    t.bigint "payment_id", null: false
    t.bigint "api_client_id", null: false
    t.string "event", null: false
    t.integer "attempt", null: false
    t.jsonb "detail", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["api_client_id", "created_at"], name: "index_payment_logs_on_api_client_id_and_created_at"
    t.index ["payment_id", "created_at", "id"], name: "index_payment_logs_on_payment_id_and_created_at_and_id"
  end

  create_table "payments", force: :cascade do |t|
    t.bigint "api_client_id", null: false
    t.string "idempotency_key", limit: 255
    t.string "request_fingerprint", null: false
    t.string "status", default: "processing", null: false
    t.bigint "amount", null: false
    t.string "currency", limit: 3, null: false
    t.string "payment_method", null: false
    t.string "description"
    t.string "provider_reference"
    t.integer "response_status"
    t.jsonb "response_body"
    t.integer "attempts", default: 0, null: false
    t.datetime "locked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["api_client_id", "created_at", "id"], name: "index_payments_on_client_and_created_at"
    t.index ["api_client_id", "idempotency_key"], name: "index_payments_on_client_and_idempotency_key", unique: true, where: "(idempotency_key IS NOT NULL)"
    t.check_constraint "amount > 0", name: "payments_amount_positive"
    t.check_constraint "status::text = ANY (ARRAY['processing'::character varying, 'succeeded'::character varying, 'failed'::character varying]::text[])", name: "payments_status_valid"
  end

  add_foreign_key "api_keys", "api_clients"
  add_foreign_key "payment_logs", "api_clients"
  add_foreign_key "payment_logs", "payments"
  add_foreign_key "payments", "api_clients"
end
