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

ActiveRecord::Schema[7.2].define(version: 2026_12_10_160000) do
  create_table "active_storage_attachments", charset: "latin1", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", charset: "latin1", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", precision: nil, null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", charset: "latin1", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "catalog_metrics", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "measurement_type_id", null: false
    t.string "key", null: false
    t.string "name", null: false
    t.string "description"
    t.bigint "unit_id", null: false
    t.string "series_type", limit: 45, default: "metric", null: false
    t.boolean "experimental", default: false, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["measurement_type_id", "key"], name: "index_catalog_metrics_on_measurement_type_id_and_key", unique: true
    t.index ["measurement_type_id"], name: "index_catalog_metrics_on_measurement_type_id"
    t.index ["name"], name: "index_catalog_metrics_on_name", unique: true
    t.index ["unit_id"], name: "index_catalog_metrics_on_unit_id"
  end

  create_table "device_connections", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "duser_id", null: false
    t.bigint "device_id", null: false
    t.string "environment", null: false
    t.text "access_token"
    t.text "refresh_token"
    t.datetime "access_expires_at"
    t.string "status", default: "connected", null: false
    t.datetime "last_synced_at"
    t.string "last_error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["device_id"], name: "index_device_connections_on_device_id"
    t.index ["duser_id", "device_id"], name: "index_device_connections_on_duser_id_and_device_id", unique: true
  end

  create_table "device_measurement_types", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "device_id", null: false
    t.bigint "measurement_type_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["device_id", "measurement_type_id"], name: "index_device_measurement_types_unique", unique: true
    t.index ["device_id"], name: "index_device_measurement_types_on_device_id"
    t.index ["measurement_type_id"], name: "index_device_measurement_types_on_measurement_type_id"
  end

  create_table "devices", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "key", null: false
    t.string "name", null: false
    t.string "manufacturer"
    t.string "import_method", null: false
    t.boolean "premium", default: false, null: false
    t.boolean "verified", default: true, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_devices_on_key", unique: true
  end

  create_table "duser_metrics", charset: "latin1", force: :cascade do |t|
    t.decimal "value", precision: 10, scale: 3, null: false
    t.datetime "occur_dttm", precision: nil, null: false
    t.bigint "duser_id", null: false
    t.bigint "metric_id", null: false
    t.datetime "created_at", precision: nil, default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.datetime "updated_at", precision: nil, default: -> { "CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP" }, null: false
    t.string "source", default: "manual", null: false
    t.string "external_id"
    t.index ["duser_id", "metric_id", "source", "external_id"], name: "index_duser_metrics_on_source_key", unique: true
    t.index ["duser_id"], name: "index_duser_metrics_on_duser_id"
    t.index ["metric_id"], name: "index_duser_metrics_on_metric_id"
  end

  create_table "duser_roles", id: false, charset: "latin1", force: :cascade do |t|
    t.bigint "duser_id", null: false
    t.bigint "role_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["duser_id", "role_id"], name: "index_dusers_roles_on_dusers_id_and_roles_id"
    t.index ["duser_id"], name: "index_dusers_roles_on_dusers_id"
  end

  create_table "dusers", charset: "latin1", force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at", precision: nil
    t.datetime "remember_created_at", precision: nil
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at", precision: nil
    t.datetime "last_sign_in_at", precision: nil
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "username", null: false
    t.date "birthdate", null: false
    t.integer "failed_attempts", default: 0, null: false
    t.string "unlock_token"
    t.datetime "locked_at", precision: nil
    t.integer "sys_setup_complete", limit: 1, default: 0
    t.index ["email"], name: "index_dusers_on_email", unique: true
    t.index ["reset_password_token"], name: "index_dusers_on_reset_password_token", unique: true
  end

  create_table "measurement_types", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "key", null: false
    t.string "name", null: false
    t.string "aggregation", null: false
    t.string "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_measurement_types_on_key", unique: true
  end

  create_table "metrics", charset: "latin1", force: :cascade do |t|
    t.string "name", null: false
    t.string "description"
    t.bigint "duser_id", null: false
    t.bigint "unit_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "series_color"
    t.string "series_type", limit: 45, default: "event", null: false
    t.boolean "visible", default: true
    t.bigint "catalog_metric_id"
    t.index ["catalog_metric_id"], name: "fk_rails_987309d44e"
    t.index ["duser_id", "catalog_metric_id"], name: "index_metrics_on_duser_and_catalog_metric", unique: true
    t.index ["duser_id"], name: "index_metrics_on_duser_id"
    t.index ["name", "duser_id"], name: "index_metrics_on_name", unique: true
    t.index ["unit_id"], name: "index_metrics_on_unit_id"
  end

  create_table "reviews", charset: "latin1", force: :cascade do |t|
    t.bigint "metric_id", null: false
    t.bigint "duser_id", null: false
    t.bigint "event_id", null: false
    t.date "start_dt", null: false
    t.date "end_dt", null: false
    t.integer "span"
    t.boolean "significant"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "roles", charset: "latin1", force: :cascade do |t|
    t.string "name"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "units", charset: "latin1", force: :cascade do |t|
    t.string "name"
    t.string "displ_name"
    t.bigint "duser_id", default: 1, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "users", charset: "latin1", force: :cascade do |t|
    t.string "first_name", limit: 30, null: false
    t.string "last_name", limit: 50, null: false
    t.date "birthdate"
    t.string "password_digest"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "email", null: false
    t.string "username", null: false
    t.bigint "role_id"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "catalog_metrics", "measurement_types"
  add_foreign_key "catalog_metrics", "units"
  add_foreign_key "device_connections", "devices"
  add_foreign_key "device_measurement_types", "devices"
  add_foreign_key "device_measurement_types", "measurement_types"
  add_foreign_key "metrics", "catalog_metrics"
end
