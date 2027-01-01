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

ActiveRecord::Schema[8.1].define(version: 2027_01_01_120000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "auth_handoffs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "provider", null: false
    t.string "purpose", default: "sign_in", null: false
    t.string "time_zone", null: false
    t.string "return_to"
    t.string "nonce_digest"
    t.bigint "user_id"
    t.datetime "requested_at", null: false
    t.datetime "expires_at", null: false
    t.datetime "used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_auth_handoffs_on_expires_at"
    t.index ["user_id"], name: "index_auth_handoffs_on_user_id"
  end

  create_table "biller_codes", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "category_id", null: false
    t.string "code", null: false
    t.integer "deadline_offset_days", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category_id"], name: "index_biller_codes_on_category_id"
    t.index ["household_id", "code"], name: "index_biller_codes_on_household_id_and_code", unique: true
    t.index ["household_id"], name: "index_biller_codes_on_household_id"
    t.check_constraint "deadline_offset_days >= 0 AND deadline_offset_days <= 10", name: "biller_codes_offset_range"
  end

  create_table "categories", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "record_type", null: false
    t.string "name_zh", null: false
    t.string "name_en"
    t.string "detail_label_zh"
    t.string "detail_label_en"
    t.boolean "detail_required", default: false, null: false
    t.integer "position", default: 0, null: false
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "autopay", default: false, null: false
    t.bigint "autopay_payment_method_id"
    t.index ["autopay_payment_method_id"], name: "index_categories_on_autopay_payment_method_id"
    t.index ["household_id", "record_type", "name_zh"], name: "index_categories_on_household_id_and_record_type_and_name_zh", unique: true
    t.index ["household_id"], name: "index_categories_on_household_id"
    t.check_constraint "record_type::text = ANY (ARRAY['expense'::character varying, 'maintenance'::character varying, 'tax'::character varying]::text[])", name: "categories_record_type"
  end

  create_table "category_aliases", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "category_id", null: false
    t.string "alias", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category_id"], name: "index_category_aliases_on_category_id"
    t.index ["household_id", "alias"], name: "index_category_aliases_on_household_id_and_alias", unique: true
    t.index ["household_id"], name: "index_category_aliases_on_household_id"
  end

  create_table "cpc_stations", force: :cascade do |t|
    t.string "code", null: false
    t.string "name", null: false
    t.string "category"
    t.string "city"
    t.string "district"
    t.string "address"
    t.decimal "lat", precision: 10, scale: 6
    t.decimal "lng", precision: 10, scale: 6
    t.boolean "self_service", default: false, null: false
    t.string "fuels", default: [], null: false, array: true
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_cpc_stations_on_code", unique: true
  end

  create_table "delivery_attempts", force: :cascade do |t|
    t.bigint "reminder_delivery_id"
    t.bigint "push_subscription_id"
    t.string "channel", null: false
    t.string "status", null: false
    t.integer "http_status"
    t.string "error"
    t.string "receipt_token_digest"
    t.datetime "attempted_at", null: false
    t.datetime "received_at"
    t.bigint "notification_id"
    t.index ["notification_id"], name: "index_delivery_attempts_on_notification_id"
    t.index ["receipt_token_digest"], name: "index_delivery_attempts_on_receipt_token_digest", unique: true, where: "(receipt_token_digest IS NOT NULL)"
    t.index ["reminder_delivery_id"], name: "index_delivery_attempts_on_reminder_delivery_id"
    t.check_constraint "num_nonnulls(reminder_delivery_id, notification_id) = 1", name: "delivery_attempts_one_owner"
  end

  create_table "dim_country", force: :cascade do |t|
    t.string "country_code", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["country_code"], name: "index_dim_country_on_country_code", unique: true
  end

  create_table "dim_date", primary_key: "date_key", id: :serial, comment: "Grain: one row = one calendar day (Asia/Taipei)", force: :cascade do |t|
    t.date "date", null: false
    t.date "week_start", null: false
    t.date "month_start", null: false
    t.boolean "is_weekend", null: false
    t.index ["date"], name: "index_dim_date_on_date", unique: true
  end

  create_table "dim_feature", comment: "Grain: one row = one feature of one area (bills, spending, vehicles)", force: :cascade do |t|
    t.string "feature_key", null: false
    t.string "area", null: false
    t.string "name", null: false
    t.boolean "from_history", default: true, null: false
    t.index ["feature_key"], name: "index_dim_feature_on_feature_key", unique: true
  end

  create_table "dim_household", comment: "Grain: one row = one household, by its key; no name", force: :cascade do |t|
    t.string "household_key", null: false
    t.date "created_on", null: false
    t.integer "member_count", default: 0, null: false
    t.string "country_code"
    t.boolean "is_demo", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["household_key"], name: "index_dim_household_on_household_key", unique: true
  end

  create_table "dim_source", force: :cascade do |t|
    t.string "source_key", null: false
    t.string "kind", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["source_key"], name: "index_dim_source_on_source_key", unique: true
  end

  create_table "dim_user", comment: "Grain: one row = one person, by their key; no name or email", force: :cascade do |t|
    t.string "user_key", null: false
    t.date "signed_up_on", null: false
    t.string "country_code"
    t.boolean "is_demo", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_key"], name: "index_dim_user_on_user_key", unique: true
  end

  create_table "drive_backup_files", force: :cascade do |t|
    t.bigint "drive_backup_id", null: false
    t.bigint "blob_id", null: false
    t.string "drive_file_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["drive_backup_id", "blob_id"], name: "index_drive_backup_files_on_drive_backup_id_and_blob_id", unique: true
  end

  create_table "drive_backups", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "connected_by_id", null: false
    t.string "google_email", null: false
    t.text "refresh_token", null: false
    t.string "folder_id"
    t.string "csv_file_id"
    t.jsonb "folders", default: {}, null: false
    t.datetime "running_since"
    t.datetime "last_backup_at"
    t.integer "bills_count", default: 0, null: false
    t.integer "photos_count", default: 0, null: false
    t.string "problem"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "found_backups", default: [], null: false
    t.string "restore_state"
    t.integer "restore_bills", default: 0, null: false
    t.integer "restore_total", default: 0, null: false
    t.integer "restore_done", default: 0, null: false
    t.integer "restore_unmatched", default: 0, null: false
    t.string "bills_every", default: "week", null: false
    t.string "spending_every", default: "week", null: false
    t.string "vehicles_every", default: "week", null: false
    t.string "spending_file_id"
    t.string "vehicles_file_id"
    t.integer "spendings_count", default: 0, null: false
    t.integer "fill_ups_count", default: 0, null: false
    t.index ["connected_by_id"], name: "index_drive_backups_on_connected_by_id"
    t.index ["household_id"], name: "index_drive_backups_on_household_id", unique: true
    t.check_constraint "bills_every::text = ANY (ARRAY['day'::character varying, 'week'::character varying, 'month'::character varying, 'tap'::character varying, 'off'::character varying]::text[])", name: "drive_backups_bills_every"
    t.check_constraint "problem::text = ANY (ARRAY['reconnect'::character varying, 'storage_full'::character varying, 'failed'::character varying]::text[])", name: "drive_backups_problem"
    t.check_constraint "restore_state::text = ANY (ARRAY['running'::character varying, 'finished'::character varying, 'failed'::character varying]::text[])", name: "drive_backups_restore_state"
    t.check_constraint "spending_every::text = ANY (ARRAY['day'::character varying, 'week'::character varying, 'month'::character varying, 'tap'::character varying, 'off'::character varying]::text[])", name: "drive_backups_spending_every"
    t.check_constraint "vehicles_every::text = ANY (ARRAY['day'::character varying, 'week'::character varying, 'month'::character varying, 'tap'::character varying, 'off'::character varying]::text[])", name: "drive_backups_vehicles_every"
  end

  create_table "exchange_rates", force: :cascade do |t|
    t.string "base", null: false
    t.string "quote", null: false
    t.date "rated_on", null: false
    t.decimal "rate", precision: 18, scale: 8, null: false
    t.date "published_on", null: false
    t.datetime "fetched_at", null: false
    t.index ["base", "quote", "rated_on"], name: "index_exchange_rates_on_base_and_quote_and_rated_on", unique: true
  end

  create_table "fct_feature_use", comment: "Grain: one row = one household x one day x one feature used that day", force: :cascade do |t|
    t.integer "date_key", null: false
    t.string "household_key", null: false
    t.string "feature_key", null: false
    t.integer "uses", default: 0, null: false
    t.index ["date_key", "household_key", "feature_key"], name: "index_fct_feature_use_grain", unique: true
  end

  create_table "fct_household_day", comment: "Grain: one row = one household x one day with any activity", force: :cascade do |t|
    t.integer "date_key", null: false
    t.string "household_key", null: false
    t.integer "bills_added", default: 0, null: false
    t.integer "bills_imported", default: 0, null: false
    t.integer "bills_paid_on_time", default: 0, null: false
    t.integer "bills_paid_late", default: 0, null: false
    t.integer "spendings_added", default: 0, null: false
    t.integer "fill_ups_added", default: 0, null: false
    t.integer "supplies_used", default: 0, null: false
    t.integer "supplies_bought", default: 0, null: false
    t.integer "supplies_added", default: 0, null: false
    t.index ["date_key", "household_key"], name: "index_fct_household_day_on_date_key_and_household_key", unique: true
  end

  create_table "fct_member_snapshot", comment: "Periodic snapshot. Grain: one row = one member x one household x one day; was_active = seen that day", force: :cascade do |t|
    t.integer "date_key", null: false
    t.string "user_key", null: false
    t.string "household_key", null: false
    t.boolean "was_active", default: false, null: false
    t.index ["date_key", "user_key", "household_key"], name: "index_fct_member_snapshot_grain", unique: true
  end

  create_table "fct_page_visit", force: :cascade do |t|
    t.integer "date_key", null: false
    t.string "page", null: false
    t.string "source_key", null: false
    t.string "device", null: false
    t.string "country_code"
    t.string "visitor_hash", null: false
    t.integer "seconds"
    t.boolean "is_bot", default: false, null: false
    t.string "bot_reason"
    t.index ["date_key"], name: "index_fct_page_visit_on_date_key"
  end

  create_table "fct_reminder_day", comment: "Grain: one row = one day x one channel (email, web_push, in_app)", force: :cascade do |t|
    t.integer "date_key", null: false
    t.string "channel", null: false
    t.integer "sent", default: 0, null: false
    t.integer "failed", default: 0, null: false
    t.integer "resolved", default: 0, null: false
    t.integer "resent", default: 0, null: false
    t.integer "failed_no_device", default: 0, null: false
    t.integer "failed_refused", default: 0, null: false
    t.integer "failed_other", default: 0, null: false
    t.index ["date_key", "channel"], name: "index_fct_reminder_day_on_date_key_and_channel", unique: true
  end

  create_table "fct_signup_journey", force: :cascade do |t|
    t.string "journey_key", null: false
    t.integer "first_date_key", null: false
    t.string "source_key", null: false
    t.string "landing", null: false
    t.string "device", null: false
    t.string "country_code"
    t.boolean "saw_features", default: false, null: false
    t.boolean "saw_guide", default: false, null: false
    t.boolean "tried_demo", default: false, null: false
    t.boolean "viewed_signup", default: false, null: false
    t.integer "signed_up_date_key"
    t.boolean "confirmed", default: false, null: false
    t.boolean "first_entry", default: false, null: false
    t.string "user_key"
    t.boolean "is_bot", default: false, null: false
    t.index ["first_date_key"], name: "index_fct_signup_journey_on_first_date_key"
    t.index ["journey_key"], name: "index_fct_signup_journey_on_journey_key", unique: true
  end

  create_table "fct_user_area_day", force: :cascade do |t|
    t.integer "date_key", null: false
    t.string "user_key", null: false
    t.string "household_key", null: false
    t.string "area", null: false
    t.index ["date_key", "user_key", "household_key", "area"], name: "index_fct_user_area_day_grain", unique: true
  end

  create_table "feature_uses", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.date "used_on", null: false
    t.string "feature_key", null: false
    t.integer "uses", default: 0, null: false
    t.index ["household_id", "used_on", "feature_key"], name: "index_feature_uses_grain", unique: true
  end

  create_table "fill_up_imports", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "user_id"
    t.string "source", default: "scooter_helper", null: false
    t.string "filename", null: false
    t.string "sha256", null: false
    t.jsonb "old_vehicles", default: [], null: false
    t.jsonb "rows", default: [], null: false
    t.integer "service_count", default: 0, null: false
    t.jsonb "choices", default: {}, null: false
    t.jsonb "before", default: {}, null: false
    t.integer "imported_count", default: 0, null: false
    t.integer "skipped_count", default: 0, null: false
    t.datetime "expires_at", null: false
    t.datetime "imported_at"
    t.datetime "undone_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["household_id"], name: "index_fill_up_imports_on_household_id"
    t.index ["user_id"], name: "index_fill_up_imports_on_user_id"
  end

  create_table "fill_ups", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "vehicle_id", null: false
    t.date "filled_on", null: false
    t.integer "odometer", null: false
    t.string "fuel", null: false
    t.decimal "litres", precision: 7, scale: 2, null: false
    t.decimal "unit_price", precision: 8, scale: 2, null: false
    t.string "discount_mode", default: "per_litre", null: false
    t.decimal "discount_value", precision: 10, scale: 2
    t.string "discount_kind"
    t.decimal "paid", precision: 12, scale: 2, null: false
    t.boolean "paid_edited", default: false, null: false
    t.string "currency", default: "TWD", null: false
    t.boolean "full_tank", default: true, null: false
    t.boolean "missed_before", default: false, null: false
    t.string "station"
    t.string "invoice_no"
    t.bigint "payment_method_id"
    t.bigint "filled_by_id"
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "fill_up_import_id"
    t.string "brand"
    t.string "cpc_station_code"
    t.string "price_source", default: "typed", null: false
    t.index ["created_by_id"], name: "index_fill_ups_on_created_by_id"
    t.index ["fill_up_import_id"], name: "index_fill_ups_on_fill_up_import_id"
    t.index ["filled_by_id"], name: "index_fill_ups_on_filled_by_id"
    t.index ["household_id", "invoice_no"], name: "index_fill_ups_on_household_id_and_invoice_no", unique: true, where: "(invoice_no IS NOT NULL)"
    t.index ["household_id"], name: "index_fill_ups_on_household_id"
    t.index ["payment_method_id"], name: "index_fill_ups_on_payment_method_id"
    t.index ["vehicle_id", "odometer"], name: "index_fill_ups_on_vehicle_id_and_odometer"
    t.index ["vehicle_id"], name: "index_fill_ups_on_vehicle_id"
    t.check_constraint "discount_mode::text = ANY (ARRAY['per_litre'::character varying, 'total'::character varying]::text[])", name: "fill_ups_discount_mode"
    t.check_constraint "fuel::text = ANY (ARRAY['92'::character varying, '95'::character varying, '98'::character varying, 'diesel'::character varying]::text[])", name: "fill_ups_fuel"
    t.check_constraint "litres > 0::numeric AND unit_price >= 0::numeric AND paid >= 0::numeric", name: "fill_ups_amounts"
  end

  create_table "forwarding_inboxes", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "inbox_token", null: false
    t.string "allowed_senders", default: [], null: false, array: true
    t.jsonb "setup_emails_sent", default: {}, null: false
    t.text "forwarding_link"
    t.string "forwarding_code"
    t.string "forwarding_from"
    t.datetime "forwarding_code_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["household_id"], name: "index_forwarding_inboxes_on_household_id", unique: true
    t.index ["inbox_token"], name: "index_forwarding_inboxes_on_inbox_token", unique: true
  end

  create_table "fuel_prices", force: :cascade do |t|
    t.string "fuel", null: false
    t.decimal "price", precision: 6, scale: 2, null: false
    t.date "effective_on", null: false
    t.string "source", default: "cpc", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["fuel", "effective_on", "source"], name: "index_fuel_prices_on_fuel_and_effective_on_and_source", unique: true
  end

  create_table "households", force: :cascade do |t|
    t.string "name", null: false
    t.string "default_currency", default: "TWD", null: false
    t.integer "reminder_lead_days", default: 3, null: false
    t.date "last_failure_summary_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "next_record_no", default: 0, null: false
    t.check_constraint "default_currency::text = ANY (ARRAY['TWD'::character varying, 'USD'::character varying]::text[])", name: "households_default_currency"
    t.check_constraint "reminder_lead_days >= 0 AND reminder_lead_days <= 30", name: "households_reminder_lead_days_range"
  end

  create_table "identities", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "provider", null: false
    t.string "uid", null: false
    t.string "email"
    t.jsonb "raw_info", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["provider", "uid"], name: "index_identities_on_provider_and_uid", unique: true
    t.index ["user_id", "provider"], name: "index_identities_on_user_id_and_provider", unique: true
    t.index ["user_id"], name: "index_identities_on_user_id"
  end

  create_table "import_batch_changes", force: :cascade do |t|
    t.bigint "import_batch_id", null: false
    t.bigint "record_id", null: false
    t.string "action", null: false
    t.jsonb "before"
    t.jsonb "after", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["import_batch_id"], name: "index_import_batch_changes_on_import_batch_id"
    t.check_constraint "action::text = ANY (ARRAY['created'::character varying, 'updated'::character varying]::text[])", name: "import_batch_changes_action"
  end

  create_table "import_batches", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "created_by_id"
    t.string "filename", null: false
    t.integer "row_count", default: 0, null: false
    t.integer "created_count", default: 0, null: false
    t.integer "updated_count", default: 0, null: false
    t.integer "unchanged_count", default: 0, null: false
    t.integer "skipped_count", default: 0, null: false
    t.datetime "undone_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_import_batches_on_created_by_id"
    t.index ["household_id"], name: "index_import_batches_on_household_id"
  end

  create_table "import_keys", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "key", null: false
    t.bigint "record_id"
    t.bigint "import_batch_id"
    t.string "status", default: "active", null: false
    t.string "source_key"
    t.string "retired_digest"
    t.datetime "pasted_back_at"
    t.datetime "created_at", null: false
    t.index ["household_id", "key"], name: "index_import_keys_on_household_id_and_key", unique: true
    t.index ["import_batch_id"], name: "index_import_keys_on_import_batch_id"
    t.index ["record_id"], name: "index_import_keys_on_record_id"
    t.check_constraint "status::text = ANY (ARRAY['active'::character varying, 'retired'::character varying]::text[])", name: "import_keys_status"
  end

  create_table "import_previews", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "user_id"
    t.string "filename", null: false
    t.string "csv_sha256", null: false
    t.jsonb "rows", default: [], null: false
    t.jsonb "choices", default: {}, null: false
    t.jsonb "record_versions", default: {}, null: false
    t.datetime "expires_at", null: false
    t.datetime "committed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["household_id"], name: "index_import_previews_on_household_id"
    t.index ["user_id"], name: "index_import_previews_on_user_id"
  end

  create_table "invitations", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "invited_by_id"
    t.string "email", null: false
    t.string "role", null: false
    t.string "token_digest", null: false
    t.datetime "expires_at"
    t.datetime "accepted_at"
    t.datetime "declined_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_invitations_on_email"
    t.index ["household_id", "email"], name: "index_invitations_one_open", unique: true, where: "((accepted_at IS NULL) AND (declined_at IS NULL) AND (revoked_at IS NULL))"
    t.index ["household_id"], name: "index_invitations_on_household_id"
    t.index ["invited_by_id"], name: "index_invitations_on_invited_by_id"
    t.index ["token_digest"], name: "index_invitations_on_token_digest", unique: true
    t.check_constraint "role::text = ANY (ARRAY['co_owner'::character varying, 'viewer'::character varying]::text[])", name: "invitations_role"
  end

  create_table "memberships", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "user_id", null: false
    t.string "role", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["household_id", "user_id"], name: "index_memberships_on_household_id_and_user_id", unique: true
    t.index ["household_id"], name: "index_memberships_on_household_id"
    t.index ["household_id"], name: "index_memberships_one_owner", unique: true, where: "((role)::text = 'owner'::text)"
    t.index ["user_id"], name: "index_memberships_on_user_id"
    t.check_constraint "role::text = ANY (ARRAY['owner'::character varying, 'co_owner'::character varying, 'viewer'::character varying]::text[])", name: "memberships_role"
  end

  create_table "notification_preferences", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "household_id", null: false
    t.boolean "web_push", null: false
    t.boolean "email", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "bill_paid"
    t.boolean "supply_alert"
    t.index ["household_id"], name: "index_notification_preferences_on_household_id"
    t.index ["user_id", "household_id"], name: "index_notification_preferences_on_user_id_and_household_id", unique: true
  end

  create_table "notifications", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "user_id", null: false
    t.string "kind", null: false
    t.string "title", null: false
    t.text "body"
    t.string "url"
    t.bigint "record_id"
    t.bigint "reminder_delivery_id"
    t.datetime "read_at"
    t.datetime "created_at", null: false
    t.datetime "fallback_emailed_at"
    t.datetime "deleted_at"
    t.bigint "reminder_delivery_ids", default: [], null: false, array: true
    t.index ["deleted_at"], name: "index_notifications_on_deleted_at", where: "(deleted_at IS NOT NULL)"
    t.index ["household_id"], name: "index_notifications_on_household_id"
    t.index ["reminder_delivery_id"], name: "index_notifications_on_reminder_delivery_id"
    t.index ["user_id", "read_at", "created_at"], name: "index_notifications_on_user_id_and_read_at_and_created_at"
  end

  create_table "page_visits", force: :cascade do |t|
    t.date "visited_on", null: false
    t.string "page", null: false
    t.string "source", null: false
    t.string "device", null: false
    t.string "visitor_hash", null: false
    t.string "time_zone"
    t.integer "seconds"
    t.datetime "created_at", null: false
    t.boolean "bot", default: false, null: false
    t.string "beacon_key"
    t.boolean "engaged"
    t.index ["beacon_key"], name: "index_page_visits_on_beacon_key", unique: true
    t.index ["visited_on"], name: "index_page_visits_on_visited_on"
  end

  create_table "payment_keywords", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "keyword", null: false
    t.bigint "payment_method_id"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["household_id", "keyword"], name: "index_payment_keywords_on_household_id_and_keyword", unique: true
    t.index ["household_id"], name: "index_payment_keywords_on_household_id"
    t.index ["payment_method_id"], name: "index_payment_keywords_on_payment_method_id"
  end

  create_table "payment_methods", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "name", null: false
    t.string "kind", default: "other", null: false
    t.string "last4"
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id"
    t.boolean "auto_assigned", default: false, null: false
    t.index ["household_id"], name: "index_payment_methods_on_household_id"
    t.index ["user_id"], name: "index_payment_methods_on_user_id"
    t.check_constraint "kind::text = ANY (ARRAY['card'::character varying, 'bank'::character varying, 'e_wallet'::character varying, 'cash'::character varying, 'other'::character varying]::text[])", name: "payment_methods_kind"
  end

  create_table "product_lookups", force: :cascade do |t|
    t.string "code", null: false
    t.string "source"
    t.string "name"
    t.string "original_name"
    t.string "brand"
    t.string "kind_guess"
    t.jsonb "raw", default: {}, null: false
    t.datetime "fetched_at", null: false
    t.index ["code"], name: "index_product_lookups_on_code", unique: true
  end

  create_table "push_subscriptions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "session_id"
    t.string "endpoint", null: false
    t.string "p256dh", null: false
    t.string "auth", null: false
    t.string "user_agent"
    t.string "device_label"
    t.datetime "last_success_at"
    t.datetime "last_receipt_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["endpoint"], name: "index_push_subscriptions_on_endpoint", unique: true
    t.index ["session_id"], name: "index_push_subscriptions_on_session_id"
    t.index ["user_id"], name: "index_push_subscriptions_on_user_id"
  end

  create_table "reauth_codes", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "purpose", null: false
    t.string "code_digest", null: false
    t.integer "attempts", default: 0, null: false
    t.datetime "expires_at", null: false
    t.datetime "used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_reauth_codes_on_user_id"
  end

  create_table "receipt_imports", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "invoice_no", null: false
    t.string "seller_tax_id"
    t.date "issued_on", null: false
    t.decimal "total", precision: 12, scale: 2, null: false
    t.bigint "record_id"
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_receipt_imports_on_created_by_id"
    t.index ["household_id", "invoice_no"], name: "index_receipt_imports_on_household_id_and_invoice_no", unique: true
    t.index ["household_id"], name: "index_receipt_imports_on_household_id"
    t.index ["record_id"], name: "index_receipt_imports_on_record_id"
  end

  create_table "receipt_item_matches", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "seller_tax_id", default: "", null: false
    t.string "receipt_text", null: false
    t.bigint "supply_id"
    t.integer "units_per_line", default: 1, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["household_id", "seller_tax_id", "receipt_text"], name: "index_receipt_item_matches_unique", unique: true
    t.index ["household_id"], name: "index_receipt_item_matches_on_household_id"
    t.index ["supply_id"], name: "index_receipt_item_matches_on_supply_id"
    t.check_constraint "units_per_line >= 1", name: "receipt_item_matches_units_positive"
  end

  create_table "receipt_sellers", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "tax_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "skip", default: false, null: false
    t.index ["household_id", "tax_id"], name: "index_receipt_sellers_on_household_id_and_tax_id", unique: true
    t.index ["household_id"], name: "index_receipt_sellers_on_household_id"
  end

  create_table "record_events", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "record_id", null: false
    t.bigint "user_id"
    t.bigint "import_batch_id"
    t.string "action", null: false
    t.jsonb "diff", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["household_id", "created_at"], name: "index_record_events_on_household_id_and_created_at"
    t.index ["record_id", "created_at"], name: "index_record_events_on_record_id_and_created_at"
    t.index ["user_id"], name: "index_record_events_on_user_id"
    t.check_constraint "action::text = ANY (ARRAY['created'::character varying, 'updated'::character varying, 'deleted'::character varying, 'marked_paid'::character varying, 'import_created'::character varying, 'import_updated'::character varying, 'import_undone'::character varying, 'template_updated'::character varying, 'reminders_restarted'::character varying, 'gas_synced'::character varying, 'gas_paid'::character varying, 'taipower_synced'::character varying, 'taipower_paid'::character varying, 'water_synced'::character varying, 'water_paid'::character varying, 'autopay_paid'::character varying]::text[])", name: "record_events_action"
  end

  create_table "records", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "record_type", null: false
    t.bigint "category_id", null: false
    t.string "title", null: false
    t.string "details"
    t.integer "period_year", null: false
    t.integer "period_start_month", null: false
    t.integer "period_end_year", null: false
    t.integer "period_end_month", null: false
    t.string "currency", default: "TWD", null: false
    t.decimal "amount_required", precision: 12, scale: 2
    t.decimal "amount_paid", precision: 12, scale: 2
    t.boolean "settled", default: false, null: false
    t.date "due_on"
    t.date "paid_on"
    t.bigint "payment_method_id"
    t.text "payment_note"
    t.date "next_due_on"
    t.string "reminder_frequency", default: "none", null: false
    t.date "reminder_starts_on"
    t.integer "record_no", null: false
    t.string "import_key"
    t.string "import_digest"
    t.datetime "imported_at"
    t.jsonb "import_snapshot"
    t.integer "lock_version", default: 0, null: false
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "import_batch_id"
    t.bigint "recurring_template_id"
    t.date "reminders_restarted_on"
    t.date "payable_from"
    t.string "bill_number"
    t.string "external_ref"
    t.decimal "amount_discount", precision: 12, scale: 2
    t.string "discount_kind"
    t.boolean "autopay", default: false, null: false
    t.index ["category_id"], name: "index_records_on_category_id"
    t.index ["created_by_id"], name: "index_records_on_created_by_id"
    t.index ["household_id", "bill_number"], name: "index_records_on_household_id_and_bill_number", where: "(bill_number IS NOT NULL)"
    t.index ["household_id", "due_on"], name: "index_records_on_household_id_and_due_on", where: "(settled = false)"
    t.index ["household_id", "external_ref"], name: "index_records_on_household_id_and_external_ref", unique: true, where: "(external_ref IS NOT NULL)"
    t.index ["household_id", "import_key"], name: "index_records_on_household_id_and_import_key", unique: true
    t.index ["household_id", "next_due_on"], name: "index_records_on_household_id_and_next_due_on", where: "(next_due_on IS NOT NULL)"
    t.index ["household_id", "period_year", "record_type"], name: "index_records_on_household_id_and_period_year_and_record_type"
    t.index ["household_id", "record_no"], name: "index_records_on_household_id_and_record_no", unique: true
    t.index ["household_id", "reminder_frequency"], name: "index_records_on_household_id_and_reminder_frequency", where: "((due_on IS NULL) AND (settled = false))"
    t.index ["import_batch_id"], name: "index_records_on_import_batch_id"
    t.index ["payment_method_id"], name: "index_records_on_payment_method_id"
    t.index ["recurring_template_id", "period_year", "period_start_month"], name: "index_records_one_per_template_period", unique: true, where: "(recurring_template_id IS NOT NULL)"
    t.check_constraint "amount_paid IS NULL OR amount_paid >= 0::numeric", name: "records_amount_paid_nonnegative"
    t.check_constraint "amount_required IS NULL OR amount_required >= 0::numeric", name: "records_amount_required_nonnegative"
    t.check_constraint "currency::text = ANY (ARRAY['TWD'::character varying, 'USD'::character varying]::text[])", name: "records_currency"
    t.check_constraint "period_start_month >= 1 AND period_start_month <= 12 AND period_end_month >= 1 AND period_end_month <= 12", name: "records_period_months"
    t.check_constraint "record_type::text = ANY (ARRAY['expense'::character varying, 'maintenance'::character varying, 'tax'::character varying]::text[])", name: "records_record_type"
    t.check_constraint "reminder_frequency::text = ANY (ARRAY['none'::character varying, 'daily'::character varying, 'every_3_days'::character varying, 'weekly'::character varying, 'biweekly'::character varying, 'monthly'::character varying]::text[])", name: "records_reminder_frequency"
  end

  create_table "recurring_templates", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "record_type", null: false
    t.bigint "category_id", null: false
    t.string "title", null: false
    t.string "details"
    t.string "currency", default: "TWD", null: false
    t.decimal "default_amount", precision: 12, scale: 2
    t.boolean "amount_fixed", default: false, null: false
    t.integer "interval_months", null: false
    t.integer "anchor_month", null: false
    t.integer "period_span_months", null: false
    t.date "starts_on", null: false
    t.integer "due_day"
    t.integer "due_month_offset", default: 0, null: false
    t.integer "lead_days", default: 7, null: false
    t.string "default_reminder_frequency", default: "none", null: false
    t.bigint "payment_method_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category_id"], name: "index_recurring_templates_on_category_id"
    t.index ["household_id"], name: "index_recurring_templates_on_household_id"
    t.index ["payment_method_id"], name: "index_recurring_templates_on_payment_method_id"
    t.check_constraint "anchor_month >= 1 AND anchor_month <= 12", name: "recurring_templates_anchor"
    t.check_constraint "due_day IS NULL OR due_day >= 1 AND due_day <= 31", name: "recurring_templates_due_day"
    t.check_constraint "due_month_offset >= 0 AND due_month_offset <= 24", name: "recurring_templates_due_offset"
    t.check_constraint "interval_months >= 1 AND interval_months <= 60", name: "recurring_templates_interval"
    t.check_constraint "lead_days >= 0 AND lead_days <= 90", name: "recurring_templates_lead_days"
    t.check_constraint "period_span_months >= 1 AND period_span_months <= 12", name: "recurring_templates_span"
    t.check_constraint "record_type::text = ANY (ARRAY['expense'::character varying, 'maintenance'::character varying, 'tax'::character varying]::text[])", name: "recurring_templates_record_type"
  end

  create_table "reminder_deliveries", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "user_id", null: false
    t.string "channel", null: false
    t.date "run_on", null: false
    t.boolean "addition", default: false, null: false
    t.string "status", default: "pending", null: false
    t.datetime "dispatched_at"
    t.string "error"
    t.integer "attempts", default: 0, null: false
    t.datetime "sent_at"
    t.datetime "failed_at"
    t.bigint "resent_by_id"
    t.datetime "resent_at"
    t.datetime "owner_notified_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "reason"
    t.string "resolution"
    t.index ["household_id", "user_id", "channel", "run_on", "addition"], name: "index_reminder_deliveries_one_per_day", unique: true
    t.index ["household_id"], name: "index_reminder_deliveries_on_household_id"
    t.index ["resent_by_id"], name: "index_reminder_deliveries_on_resent_by_id"
    t.index ["status", "dispatched_at"], name: "index_reminder_deliveries_on_status_and_dispatched_at"
    t.index ["user_id"], name: "index_reminder_deliveries_on_user_id"
    t.check_constraint "channel::text = ANY (ARRAY['in_app'::character varying, 'email'::character varying, 'web_push'::character varying]::text[])", name: "reminder_deliveries_channel"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying, 'awaiting_receipt'::character varying, 'sent'::character varying, 'failed'::character varying, 'resolved'::character varying]::text[])", name: "reminder_deliveries_status"
  end

  create_table "reminder_logs", force: :cascade do |t|
    t.bigint "record_id", null: false
    t.bigint "user_id", null: false
    t.string "kind", null: false
    t.string "channel", null: false
    t.date "scheduled_on", null: false
    t.boolean "snoozed", default: false, null: false
    t.bigint "reminder_delivery_id"
    t.datetime "created_at", null: false
    t.index ["record_id", "user_id", "kind", "channel", "scheduled_on"], name: "index_reminder_logs_claim", unique: true
    t.index ["reminder_delivery_id"], name: "index_reminder_logs_on_reminder_delivery_id"
    t.index ["user_id"], name: "index_reminder_logs_on_user_id"
  end

  create_table "reminder_snoozes", force: :cascade do |t|
    t.bigint "record_id", null: false
    t.bigint "user_id", null: false
    t.date "until_on", null: false
    t.datetime "created_at", null: false
    t.index ["record_id", "user_id"], name: "index_reminder_snoozes_on_record_id_and_user_id", unique: true
    t.index ["user_id"], name: "index_reminder_snoozes_on_user_id"
  end

  create_table "security_events", force: :cascade do |t|
    t.bigint "user_id"
    t.bigint "actor_id"
    t.bigint "household_id"
    t.string "kind", null: false
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["household_id", "created_at"], name: "index_security_events_on_household_id_and_created_at"
    t.index ["user_id", "created_at"], name: "index_security_events_on_user_id_and_created_at"
  end

  create_table "sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "last_seen_at", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "reauthenticated_at"
    t.index ["expires_at"], name: "index_sessions_on_expires_at"
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "signup_journeys", force: :cascade do |t|
    t.string "token", null: false
    t.string "source", null: false
    t.string "landing", null: false
    t.string "device", null: false
    t.string "time_zone"
    t.datetime "first_seen_at", null: false
    t.datetime "features_at"
    t.datetime "guide_at"
    t.datetime "demo_at"
    t.datetime "signup_view_at"
    t.datetime "signed_up_at"
    t.bigint "user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "reported_at"
    t.boolean "engaged"
    t.index ["first_seen_at"], name: "index_signup_journeys_on_first_seen_at"
    t.index ["token"], name: "index_signup_journeys_on_token", unique: true
    t.index ["user_id"], name: "index_signup_journeys_on_user_id", unique: true
  end

  create_table "solid_cable_messages", force: :cascade do |t|
    t.binary "channel", null: false
    t.binary "payload", null: false
    t.datetime "created_at", null: false
    t.bigint "channel_hash", null: false
    t.index ["channel_hash"], name: "index_solid_cable_messages_on_channel_hash"
    t.index ["created_at"], name: "index_solid_cable_messages_on_created_at"
  end

  create_table "solid_cache_entries", force: :cascade do |t|
    t.binary "key", null: false
    t.binary "value", null: false
    t.datetime "created_at", null: false
    t.bigint "key_hash", null: false
    t.integer "byte_size", null: false
    t.index ["byte_size"], name: "index_solid_cache_entries_on_byte_size"
    t.index ["key_hash", "byte_size"], name: "index_solid_cache_entries_on_key_hash_and_byte_size"
    t.index ["key_hash"], name: "index_solid_cache_entries_on_key_hash", unique: true
  end

  create_table "solid_queue_batch_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "batch_id", null: false
    t.datetime "created_at", null: false
    t.index ["batch_id"], name: "index_solid_queue_batch_executions_on_batch_id"
    t.index ["job_id"], name: "index_solid_queue_batch_executions_on_job_id", unique: true
  end

  create_table "solid_queue_batches", force: :cascade do |t|
    t.string "active_job_batch_id"
    t.string "description"
    t.text "on_finish"
    t.text "on_success"
    t.text "on_failure"
    t.text "metadata"
    t.integer "total_jobs", default: 0, null: false
    t.integer "completed_jobs", default: 0, null: false
    t.integer "failed_jobs", default: 0, null: false
    t.datetime "enqueued_at"
    t.datetime "finished_at"
    t.datetime "failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active_job_batch_id"], name: "index_solid_queue_batches_on_active_job_batch_id", unique: true
    t.index ["finished_at"], name: "index_solid_queue_batches_on_finished_at"
  end

  create_table "solid_queue_blocked_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.string "concurrency_key", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.index ["concurrency_key", "priority", "job_id"], name: "index_solid_queue_blocked_executions_for_release"
    t.index ["expires_at", "concurrency_key"], name: "index_solid_queue_blocked_executions_for_maintenance"
    t.index ["job_id"], name: "index_solid_queue_blocked_executions_on_job_id", unique: true
  end

  create_table "solid_queue_claimed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "process_id"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_claimed_executions_on_job_id", unique: true
    t.index ["process_id", "job_id"], name: "index_solid_queue_claimed_executions_on_process_id_and_job_id"
  end

  create_table "solid_queue_failed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.text "error"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_failed_executions_on_job_id", unique: true
  end

  create_table "solid_queue_jobs", force: :cascade do |t|
    t.string "queue_name", null: false
    t.string "class_name", null: false
    t.text "arguments"
    t.integer "priority", default: 0, null: false
    t.string "active_job_id"
    t.datetime "scheduled_at"
    t.datetime "finished_at"
    t.string "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "batch_id"
    t.index ["active_job_id"], name: "index_solid_queue_jobs_on_active_job_id"
    t.index ["batch_id"], name: "index_solid_queue_jobs_on_batch_id"
    t.index ["class_name"], name: "index_solid_queue_jobs_on_class_name"
    t.index ["finished_at"], name: "index_solid_queue_jobs_on_finished_at"
    t.index ["queue_name", "finished_at"], name: "index_solid_queue_jobs_for_filtering"
    t.index ["scheduled_at", "finished_at"], name: "index_solid_queue_jobs_for_alerting"
  end

  create_table "solid_queue_pauses", force: :cascade do |t|
    t.string "queue_name", null: false
    t.datetime "created_at", null: false
    t.index ["queue_name"], name: "index_solid_queue_pauses_on_queue_name", unique: true
  end

  create_table "solid_queue_processes", force: :cascade do |t|
    t.string "kind", null: false
    t.datetime "last_heartbeat_at", null: false
    t.bigint "supervisor_id"
    t.integer "pid", null: false
    t.string "hostname"
    t.text "metadata"
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.index ["last_heartbeat_at"], name: "index_solid_queue_processes_on_last_heartbeat_at"
    t.index ["name", "supervisor_id"], name: "index_solid_queue_processes_on_name_and_supervisor_id", unique: true
    t.index ["supervisor_id"], name: "index_solid_queue_processes_on_supervisor_id"
  end

  create_table "solid_queue_ready_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_ready_executions_on_job_id", unique: true
    t.index ["priority", "job_id"], name: "index_solid_queue_poll_all"
    t.index ["queue_name", "priority", "job_id"], name: "index_solid_queue_poll_by_queue"
  end

  create_table "solid_queue_recurring_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "task_key", null: false
    t.datetime "run_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_recurring_executions_on_job_id", unique: true
    t.index ["task_key", "run_at"], name: "index_solid_queue_recurring_executions_on_task_key_and_run_at", unique: true
  end

  create_table "solid_queue_recurring_tasks", force: :cascade do |t|
    t.string "key", null: false
    t.string "schedule", null: false
    t.string "command", limit: 2048
    t.string "class_name"
    t.text "arguments"
    t.string "queue_name"
    t.integer "priority", default: 0
    t.boolean "static", default: true, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_solid_queue_recurring_tasks_on_key", unique: true
    t.index ["static"], name: "index_solid_queue_recurring_tasks_on_static"
  end

  create_table "solid_queue_scheduled_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "scheduled_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_scheduled_executions_on_job_id", unique: true
    t.index ["scheduled_at", "priority", "job_id"], name: "index_solid_queue_dispatch_all"
  end

  create_table "solid_queue_semaphores", force: :cascade do |t|
    t.string "key", null: false
    t.integer "value", default: 1, null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_solid_queue_semaphores_on_expires_at"
    t.index ["key", "value"], name: "index_solid_queue_semaphores_on_key_and_value"
    t.index ["key"], name: "index_solid_queue_semaphores_on_key", unique: true
  end

  create_table "spending_imports", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "user_id", null: false
    t.string "source", default: "cwmoney", null: false
    t.string "filename", null: false
    t.string "sha256", null: false
    t.jsonb "kinds", default: [], null: false
    t.jsonb "accounts", default: [], null: false
    t.jsonb "rows", default: [], null: false
    t.jsonb "skipped", default: {}, null: false
    t.jsonb "choices", default: {}, null: false
    t.jsonb "made", default: {}, null: false
    t.integer "imported_count", default: 0, null: false
    t.datetime "expires_at", null: false
    t.datetime "imported_at"
    t.datetime "undone_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["household_id", "user_id", "sha256"], name: "index_spending_imports_on_household_id_and_user_id_and_sha256"
    t.index ["household_id"], name: "index_spending_imports_on_household_id"
    t.index ["user_id"], name: "index_spending_imports_on_user_id"
  end

  create_table "spending_kinds", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "user_id", null: false
    t.string "name_zh", null: false
    t.string "name_en"
    t.string "color"
    t.integer "position", default: 0, null: false
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["household_id"], name: "index_spending_kinds_on_household_id"
    t.index ["user_id", "household_id", "name_zh"], name: "index_spending_kinds_on_user_id_and_household_id_and_name_zh", unique: true
    t.index ["user_id"], name: "index_spending_kinds_on_user_id"
    t.check_constraint "color IS NULL OR (color::text = ANY (ARRAY['blue'::character varying, 'navy'::character varying, 'purple'::character varying, 'berry'::character varying, 'pink'::character varying, 'orange'::character varying, 'brown'::character varying, 'green'::character varying, 'moss'::character varying, 'teal'::character varying]::text[]))", name: "spending_kinds_color"
  end

  create_table "spendings", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "user_id", null: false
    t.bigint "spending_kind_id", null: false
    t.bigint "payment_method_id"
    t.date "spent_on", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.string "currency", default: "TWD", null: false
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "memo"
    t.uuid "spending_import_id"
    t.string "source_key"
    t.index ["household_id"], name: "index_spendings_on_household_id"
    t.index ["payment_method_id"], name: "index_spendings_on_payment_method_id"
    t.index ["spending_import_id"], name: "index_spendings_on_spending_import_id"
    t.index ["spending_kind_id"], name: "index_spendings_on_spending_kind_id"
    t.index ["user_id", "household_id", "source_key"], name: "index_spendings_on_source_key", where: "(source_key IS NOT NULL)"
    t.index ["user_id", "household_id", "spent_on"], name: "index_spendings_on_user_id_and_household_id_and_spent_on"
    t.check_constraint "amount > 0::numeric AND amount < 1000000::numeric", name: "spendings_amount_positive"
  end

  create_table "spike_push_sends", force: :cascade do |t|
    t.bigint "spike_push_subscription_id", null: false
    t.string "receipt_token", null: false
    t.datetime "scheduled_for", null: false
    t.datetime "sent_at"
    t.integer "http_status"
    t.string "error"
    t.datetime "received_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["receipt_token"], name: "index_spike_push_sends_on_receipt_token", unique: true
    t.index ["spike_push_subscription_id"], name: "index_spike_push_sends_on_spike_push_subscription_id"
  end

  create_table "spike_push_subscriptions", force: :cascade do |t|
    t.string "endpoint", null: false
    t.string "p256dh", null: false
    t.string "auth", null: false
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["endpoint"], name: "index_spike_push_subscriptions_on_endpoint", unique: true
  end

  create_table "supplies", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "name", null: false
    t.string "unit", default: "piece", null: false
    t.integer "level", default: 0, null: false
    t.datetime "level_at", null: false
    t.decimal "usage_per_day", precision: 10, scale: 4
    t.integer "guess_days_per_unit"
    t.integer "lead_days", default: 3, null: false
    t.integer "alert_when_left", default: 0, null: false
    t.string "alert_state", default: "ok", null: false
    t.datetime "alerted_at"
    t.datetime "archived_at"
    t.bigint "created_by_id"
    t.integer "lock_version", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "supply_category_id", null: false
    t.string "former_names", default: [], null: false, array: true
    t.string "packed_in"
    t.datetime "pieces_declined_at"
    t.boolean "used_takes_pack", default: false, null: false
    t.datetime "box_opened_at"
    t.datetime "box_later_at"
    t.datetime "box_reminded_at"
    t.datetime "kept_at"
    t.index ["created_by_id"], name: "index_supplies_on_created_by_id"
    t.index ["household_id"], name: "index_supplies_on_household_id"
    t.index ["supply_category_id"], name: "index_supplies_on_supply_category_id"
    t.check_constraint "(unit::text = ANY (ARRAY['piece'::character varying, 'roll'::character varying, 'bottle'::character varying, 'can'::character varying, 'pack'::character varying, 'box'::character varying, 'bag'::character varying, 'tablet'::character varying, 'capsule'::character varying, 'sachet'::character varying, 'sheet'::character varying, 'tube'::character varying, 'pair'::character varying]::text[])) OR unit::text ~ '^u[0-9]+$'::text", name: "supplies_unit"
    t.check_constraint "alert_state::text = ANY (ARRAY['ok'::character varying, 'low'::character varying, 'out'::character varying]::text[])", name: "supplies_alert_state"
    t.check_constraint "alert_when_left >= 0", name: "supplies_alert_when_left_not_negative"
    t.check_constraint "guess_days_per_unit IS NULL OR guess_days_per_unit >= 1", name: "supplies_guess_days"
    t.check_constraint "lead_days >= 0 AND lead_days <= 30", name: "supplies_lead_days"
    t.check_constraint "level >= 0", name: "supplies_level_not_negative"
  end

  create_table "supply_barcodes", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "supply_id", null: false
    t.string "code", null: false
    t.datetime "created_at", null: false
    t.string "product_name"
    t.index ["household_id", "code"], name: "index_supply_barcodes_on_household_id_and_code", unique: true
    t.index ["household_id"], name: "index_supply_barcodes_on_household_id"
    t.index ["supply_id"], name: "index_supply_barcodes_on_supply_id"
  end

  create_table "supply_categories", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "name_zh"
    t.string "name_en"
    t.string "key"
    t.boolean "perishable", default: false, null: false
    t.integer "position", default: 0, null: false
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "color"
    t.index ["household_id", "key"], name: "index_supply_categories_on_household_id_and_key", unique: true, where: "(key IS NOT NULL)"
    t.index ["household_id", "name_zh"], name: "index_supply_categories_on_household_id_and_name_zh", unique: true
    t.index ["household_id"], name: "index_supply_categories_on_household_id"
    t.check_constraint "color::text = ANY (ARRAY['blue'::character varying, 'navy'::character varying, 'purple'::character varying, 'berry'::character varying, 'pink'::character varying, 'orange'::character varying, 'brown'::character varying, 'green'::character varying, 'moss'::character varying, 'teal'::character varying]::text[])", name: "supply_categories_color"
  end

  create_table "supply_category_colors", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "supply_category_id", null: false
    t.string "color", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["supply_category_id"], name: "index_supply_category_colors_on_supply_category_id"
    t.index ["user_id", "supply_category_id"], name: "index_supply_category_colors_on_user_id_and_supply_category_id", unique: true
    t.check_constraint "color::text = ANY (ARRAY['blue'::character varying, 'navy'::character varying, 'purple'::character varying, 'berry'::character varying, 'pink'::character varying, 'orange'::character varying, 'brown'::character varying, 'green'::character varying, 'moss'::character varying, 'teal'::character varying]::text[])", name: "supply_category_colors_color"
  end

  create_table "supply_counts", force: :cascade do |t|
    t.bigint "supply_id", null: false
    t.datetime "counted_at", null: false
    t.integer "level", null: false
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.string "used_product"
    t.jsonb "by_product"
    t.bigint "used_purchase_id"
    t.boolean "used_no_purchase", default: false, null: false
    t.boolean "used_one", default: false, null: false
    t.integer "used_count", default: 1, null: false
    t.index ["created_by_id"], name: "index_supply_counts_on_created_by_id"
    t.index ["supply_id"], name: "index_supply_counts_on_supply_id"
    t.index ["used_purchase_id"], name: "index_supply_counts_on_used_purchase_id"
    t.check_constraint "level >= 0", name: "supply_counts_level_not_negative"
  end

  create_table "supply_favorites", force: :cascade do |t|
    t.bigint "supply_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.index ["supply_id", "user_id"], name: "index_supply_favorites_on_supply_id_and_user_id", unique: true
    t.index ["user_id"], name: "index_supply_favorites_on_user_id"
  end

  create_table "supply_prices", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "supply_id", null: false
    t.string "product_name"
    t.string "store"
    t.integer "quantity", null: false
    t.decimal "total_price", precision: 12, scale: 2, null: false
    t.string "currency", default: "TWD", null: false
    t.date "purchased_on", null: false
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "paid_currency"
    t.decimal "paid_total", precision: 12, scale: 2
    t.decimal "exchange_rate", precision: 18, scale: 8
    t.string "paid_by"
    t.decimal "card_fee_percent", precision: 4, scale: 2
    t.boolean "card_fee_included"
    t.integer "pack_size"
    t.string "pack_unit"
    t.string "pack_name"
    t.index ["created_by_id"], name: "index_supply_prices_on_created_by_id"
    t.index ["household_id"], name: "index_supply_prices_on_household_id"
    t.index ["supply_id"], name: "index_supply_prices_on_supply_id"
    t.check_constraint "(paid_currency IS NULL) = (paid_total IS NULL)", name: "supply_prices_paid_currency_and_total"
    t.check_constraint "pack_name IS NULL OR (pack_name::text = ANY (ARRAY['pack'::character varying, 'box'::character varying, 'bag'::character varying]::text[]))", name: "supply_prices_pack_name"
    t.check_constraint "pack_size IS NULL OR pack_size >= 2", name: "supply_prices_pack_size"
    t.check_constraint "pack_unit IS NULL OR (pack_unit::text = ANY (ARRAY['piece'::character varying, 'roll'::character varying, 'bottle'::character varying, 'can'::character varying, 'tablet'::character varying, 'capsule'::character varying, 'sachet'::character varying, 'sheet'::character varying, 'tube'::character varying, 'pair'::character varying]::text[])) OR pack_unit::text ~ '^u[0-9]+$'::text", name: "supply_prices_pack_unit"
    t.check_constraint "paid_by::text = ANY (ARRAY['card'::character varying, 'cash'::character varying]::text[])", name: "supply_prices_paid_by_known"
    t.check_constraint "quantity > 0", name: "supply_prices_quantity_positive"
    t.check_constraint "total_price >= 0::numeric", name: "supply_prices_total_not_negative"
  end

  create_table "supply_purchases", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "supply_id", null: false
    t.date "purchased_on", null: false
    t.integer "quantity", null: false
    t.decimal "total_price", precision: 12, scale: 2
    t.string "currency", default: "TWD", null: false
    t.string "store"
    t.date "expires_on"
    t.integer "left_before", null: false
    t.bigint "record_id"
    t.bigint "receipt_import_id"
    t.datetime "expiry_alerted_at"
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "product_name"
    t.datetime "stocked_at"
    t.string "paid_currency"
    t.decimal "paid_total", precision: 12, scale: 2
    t.decimal "exchange_rate", precision: 18, scale: 8
    t.string "paid_by"
    t.decimal "card_fee_percent", precision: 4, scale: 2
    t.boolean "card_fee_included"
    t.integer "pack_size"
    t.string "pack_unit"
    t.string "pack_name"
    t.index ["created_by_id"], name: "index_supply_purchases_on_created_by_id"
    t.index ["household_id"], name: "index_supply_purchases_on_household_id"
    t.index ["receipt_import_id"], name: "index_supply_purchases_on_receipt_import_id"
    t.index ["record_id"], name: "index_supply_purchases_on_record_id"
    t.index ["supply_id"], name: "index_supply_purchases_on_supply_id"
    t.check_constraint "(paid_currency IS NULL) = (paid_total IS NULL)", name: "supply_purchases_paid_currency_and_total"
    t.check_constraint "left_before >= 0", name: "supply_purchases_left_before_not_negative"
    t.check_constraint "pack_name IS NULL OR (pack_name::text = ANY (ARRAY['pack'::character varying, 'box'::character varying, 'bag'::character varying]::text[]))", name: "supply_purchases_pack_name"
    t.check_constraint "pack_size IS NULL OR pack_size >= 2", name: "supply_purchases_pack_size"
    t.check_constraint "pack_unit IS NULL OR (pack_unit::text = ANY (ARRAY['piece'::character varying, 'roll'::character varying, 'bottle'::character varying, 'can'::character varying, 'tablet'::character varying, 'capsule'::character varying, 'sachet'::character varying, 'sheet'::character varying, 'tube'::character varying, 'pair'::character varying]::text[])) OR pack_unit::text ~ '^u[0-9]+$'::text", name: "supply_purchases_pack_unit"
    t.check_constraint "paid_by::text = ANY (ARRAY['card'::character varying, 'cash'::character varying]::text[])", name: "supply_purchases_paid_by_known"
    t.check_constraint "quantity > 0", name: "supply_purchases_quantity_positive"
    t.check_constraint "total_price >= 0::numeric", name: "supply_purchases_total_not_negative"
  end

  create_table "supply_units", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "one", null: false
    t.string "other", null: false
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "household_id, lower((one)::text)", name: "index_supply_units_on_household_and_one", unique: true
    t.index ["created_by_id"], name: "index_supply_units_on_created_by_id"
    t.index ["household_id"], name: "index_supply_units_on_household_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email_address"
    t.string "unconfirmed_email"
    t.datetime "email_confirmed_at"
    t.string "password_digest"
    t.string "display_name"
    t.string "locale"
    t.string "time_zone", default: "Asia/Taipei", null: false
    t.integer "reminder_hour", default: 8, null: false
    t.boolean "push_show_amounts", default: true, null: false
    t.bigint "last_household_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "supply_palette", default: "earthy", null: false
    t.string "seen_tips", default: [], null: false, array: true
    t.boolean "demo", default: false, null: false
    t.datetime "push_refused_at"
    t.string "push_refused_device"
    t.string "signup_source"
    t.string "settings_folded", default: [], null: false, array: true
    t.string "dashboard_hidden", default: [], null: false, array: true
    t.bigint "autopay_seen", default: [], null: false, array: true
    t.datetime "update_everywhere_at"
    t.index ["email_address"], name: "index_users_on_email_address", unique: true, where: "(email_address IS NOT NULL)"
    t.index ["unconfirmed_email"], name: "index_users_on_unconfirmed_email"
    t.check_constraint "supply_palette::text = ANY (ARRAY['earthy'::character varying, 'clear'::character varying]::text[])", name: "users_supply_palette"
  end

  create_table "utility_accounts", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "customer_code"
    t.bigint "category_id", null: false
    t.bigint "payment_method_id"
    t.boolean "enabled", default: true, null: false
    t.datetime "last_checked_at"
    t.datetime "last_success_at"
    t.text "last_error"
    t.jsonb "activity", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "type", null: false
    t.date "missing_mail_warned_for"
    t.date "last_bill_on"
    t.index ["category_id"], name: "index_utility_accounts_on_category_id"
    t.index ["household_id", "type"], name: "index_utility_accounts_on_household_id_and_type", unique: true
    t.index ["payment_method_id"], name: "index_utility_accounts_on_payment_method_id"
    t.index ["type", "customer_code"], name: "index_utility_accounts_on_type_and_customer_code", unique: true, where: "(customer_code IS NOT NULL)"
    t.check_constraint "type::text = ANY (ARRAY['GasAccount'::character varying, 'ElectricityAccount'::character varying, 'WaterAccount'::character varying]::text[])", name: "utility_accounts_type"
  end

  create_table "vehicles", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "kind", null: false
    t.string "brand"
    t.string "model"
    t.integer "year"
    t.string "nickname"
    t.string "plate"
    t.string "fuel", null: false
    t.decimal "tank_litres", precision: 6, scale: 1
    t.integer "start_odometer", default: 0, null: false
    t.integer "position", default: 0, null: false
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "fill_up_import_id"
    t.string "color"
    t.string "body_style"
    t.index ["fill_up_import_id"], name: "index_vehicles_on_fill_up_import_id"
    t.index ["household_id"], name: "index_vehicles_on_household_id"
    t.check_constraint "color IS NULL OR (color::text = ANY (ARRAY['white'::character varying, 'black'::character varying, 'silver'::character varying, 'gray'::character varying, 'red'::character varying, 'blue'::character varying, 'green'::character varying, 'yellow'::character varying, 'orange'::character varying, 'brown'::character varying]::text[]))", name: "vehicles_color"
    t.check_constraint "fuel::text = ANY (ARRAY['92'::character varying, '95'::character varying, '98'::character varying, 'diesel'::character varying]::text[])", name: "vehicles_fuel"
    t.check_constraint "kind::text = ANY (ARRAY['car'::character varying, 'scooter'::character varying]::text[])", name: "vehicles_kind"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "auth_handoffs", "users", on_delete: :cascade
  add_foreign_key "biller_codes", "categories"
  add_foreign_key "biller_codes", "households"
  add_foreign_key "categories", "households"
  add_foreign_key "categories", "payment_methods", column: "autopay_payment_method_id", on_delete: :nullify
  add_foreign_key "category_aliases", "categories"
  add_foreign_key "category_aliases", "households"
  add_foreign_key "delivery_attempts", "notifications", on_delete: :cascade
  add_foreign_key "delivery_attempts", "reminder_deliveries", on_delete: :cascade
  add_foreign_key "drive_backup_files", "drive_backups", on_delete: :cascade
  add_foreign_key "drive_backups", "households"
  add_foreign_key "drive_backups", "users", column: "connected_by_id"
  add_foreign_key "feature_uses", "households"
  add_foreign_key "fill_up_imports", "households"
  add_foreign_key "fill_up_imports", "users", on_delete: :nullify
  add_foreign_key "fill_ups", "fill_up_imports", on_delete: :nullify
  add_foreign_key "fill_ups", "households"
  add_foreign_key "fill_ups", "payment_methods", on_delete: :nullify
  add_foreign_key "fill_ups", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "fill_ups", "users", column: "filled_by_id", on_delete: :nullify
  add_foreign_key "fill_ups", "vehicles"
  add_foreign_key "forwarding_inboxes", "households"
  add_foreign_key "identities", "users"
  add_foreign_key "import_batch_changes", "import_batches"
  add_foreign_key "import_batches", "households"
  add_foreign_key "import_batches", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "import_keys", "households"
  add_foreign_key "import_keys", "import_batches", on_delete: :nullify
  add_foreign_key "import_keys", "records", on_delete: :nullify
  add_foreign_key "import_previews", "households"
  add_foreign_key "import_previews", "users", on_delete: :cascade
  add_foreign_key "invitations", "households"
  add_foreign_key "invitations", "users", column: "invited_by_id", on_delete: :nullify
  add_foreign_key "memberships", "households"
  add_foreign_key "memberships", "users"
  add_foreign_key "notification_preferences", "households"
  add_foreign_key "notification_preferences", "users"
  add_foreign_key "notifications", "households"
  add_foreign_key "notifications", "reminder_deliveries", on_delete: :nullify
  add_foreign_key "notifications", "users", on_delete: :cascade
  add_foreign_key "payment_keywords", "households"
  add_foreign_key "payment_keywords", "payment_methods", on_delete: :nullify
  add_foreign_key "payment_methods", "households"
  add_foreign_key "payment_methods", "users", on_delete: :nullify
  add_foreign_key "push_subscriptions", "sessions", on_delete: :nullify
  add_foreign_key "push_subscriptions", "users"
  add_foreign_key "reauth_codes", "users", on_delete: :cascade
  add_foreign_key "receipt_imports", "households"
  add_foreign_key "receipt_imports", "records", on_delete: :nullify
  add_foreign_key "receipt_imports", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "receipt_item_matches", "households"
  add_foreign_key "receipt_item_matches", "supplies", on_delete: :nullify
  add_foreign_key "receipt_sellers", "households"
  add_foreign_key "record_events", "households"
  add_foreign_key "record_events", "users", on_delete: :nullify
  add_foreign_key "records", "categories"
  add_foreign_key "records", "households"
  add_foreign_key "records", "import_batches", on_delete: :nullify
  add_foreign_key "records", "payment_methods", on_delete: :nullify
  add_foreign_key "records", "recurring_templates", on_delete: :nullify
  add_foreign_key "records", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "recurring_templates", "categories"
  add_foreign_key "recurring_templates", "households"
  add_foreign_key "recurring_templates", "payment_methods", on_delete: :nullify
  add_foreign_key "reminder_deliveries", "households"
  add_foreign_key "reminder_deliveries", "users"
  add_foreign_key "reminder_deliveries", "users", column: "resent_by_id", on_delete: :nullify
  add_foreign_key "reminder_logs", "records", on_delete: :cascade
  add_foreign_key "reminder_logs", "reminder_deliveries", on_delete: :nullify
  add_foreign_key "reminder_logs", "users", on_delete: :cascade
  add_foreign_key "reminder_snoozes", "records", on_delete: :cascade
  add_foreign_key "reminder_snoozes", "users", on_delete: :cascade
  add_foreign_key "sessions", "users"
  add_foreign_key "signup_journeys", "users", on_delete: :cascade
  add_foreign_key "solid_queue_batch_executions", "solid_queue_batches", column: "batch_id", on_delete: :cascade
  add_foreign_key "solid_queue_batch_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_blocked_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_claimed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_failed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_ready_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_recurring_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_scheduled_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "spending_imports", "households"
  add_foreign_key "spending_imports", "users"
  add_foreign_key "spending_kinds", "households"
  add_foreign_key "spending_kinds", "users"
  add_foreign_key "spendings", "households"
  add_foreign_key "spendings", "payment_methods", on_delete: :nullify
  add_foreign_key "spendings", "spending_imports"
  add_foreign_key "spendings", "spending_kinds"
  add_foreign_key "spendings", "users"
  add_foreign_key "spike_push_sends", "spike_push_subscriptions", on_delete: :cascade
  add_foreign_key "supplies", "households"
  add_foreign_key "supplies", "supply_categories"
  add_foreign_key "supplies", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "supply_barcodes", "households"
  add_foreign_key "supply_barcodes", "supplies"
  add_foreign_key "supply_categories", "households"
  add_foreign_key "supply_category_colors", "supply_categories", on_delete: :cascade
  add_foreign_key "supply_category_colors", "users", on_delete: :cascade
  add_foreign_key "supply_counts", "supplies"
  add_foreign_key "supply_counts", "supply_purchases", column: "used_purchase_id", on_delete: :nullify
  add_foreign_key "supply_counts", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "supply_favorites", "supplies", on_delete: :cascade
  add_foreign_key "supply_favorites", "users", on_delete: :cascade
  add_foreign_key "supply_prices", "households"
  add_foreign_key "supply_prices", "supplies"
  add_foreign_key "supply_prices", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "supply_purchases", "households"
  add_foreign_key "supply_purchases", "receipt_imports", on_delete: :nullify
  add_foreign_key "supply_purchases", "records", on_delete: :nullify
  add_foreign_key "supply_purchases", "supplies"
  add_foreign_key "supply_purchases", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "supply_units", "households"
  add_foreign_key "supply_units", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "users", "households", column: "last_household_id", on_delete: :nullify
  add_foreign_key "utility_accounts", "categories"
  add_foreign_key "utility_accounts", "households"
  add_foreign_key "utility_accounts", "payment_methods"
  add_foreign_key "vehicles", "fill_up_imports", on_delete: :nullify
  add_foreign_key "vehicles", "households"
end
