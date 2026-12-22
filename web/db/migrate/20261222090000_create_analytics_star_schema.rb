# The analytics star schema: fct_ tables hold counts, dim_ tables describe what they're grouped by.
# Each table's grain ("one row = …") is in its comment. Nothing here can name a person or a household:
# households and users appear only as household_key / user_key, a hash of their id with a secret
# derived from secret_key_base (Analytics::Warehouse.key), so no household_id or user_id column exists
# and deleting a household or an account leaves only anonymous counts behind.
# Filled by Analytics::Warehouse from db/analytics/*.sql (bin/rails analytics:build / backfill / snapshot).
class CreateAnalyticsStarSchema < ActiveRecord::Migration[8.1]
  def change
    create_table :dim_date, id: false, comment: "Grain: one row = one calendar day (Asia/Taipei)" do |t|
      t.integer :date_key, null: false, primary_key: true # 20261221
      t.date :date, null: false
      t.date :week_start, null: false # Monday
      t.date :month_start, null: false
      t.boolean :is_weekend, null: false
    end
    add_index :dim_date, :date, unique: true

    create_table :dim_household, comment: "Grain: one row = one household, by its key; no name" do |t|
      t.string :household_key, null: false
      t.date :created_on, null: false
      t.integer :member_count, null: false, default: 0
      t.string :country_code # from the owner's time zone; nil when it names no country
      t.boolean :is_demo, null: false, default: false
      t.timestamps
    end
    add_index :dim_household, :household_key, unique: true

    create_table :dim_user, comment: "Grain: one row = one person, by their key; no name or email" do |t|
      t.string :user_key, null: false
      t.date :signed_up_on, null: false
      t.string :country_code # from their time zone; nil when it names no country
      t.boolean :is_demo, null: false, default: false
      t.timestamps
    end
    add_index :dim_user, :user_key, unique: true

    create_table :dim_feature, comment: "Grain: one row = one feature of one area (bills, spending, vehicles)" do |t|
      t.string :feature_key, null: false # bills.add
      t.string :area, null: false
      t.string :name, null: false
    end
    add_index :dim_feature, :feature_key, unique: true

    create_table :fct_household_day, comment: "Grain: one row = one household x one day with any activity" do |t|
      t.integer :date_key, null: false
      t.string :household_key, null: false
      t.integer :bills_added, null: false, default: 0
      t.integer :bills_imported, null: false, default: 0
      t.integer :bills_paid_on_time, null: false, default: 0
      t.integer :bills_paid_late, null: false, default: 0
      t.integer :spendings_added, null: false, default: 0
      t.integer :fill_ups_added, null: false, default: 0
      t.integer :supplies_used, null: false, default: 0
    end
    add_index :fct_household_day, %i[date_key household_key], unique: true

    create_table :fct_member_snapshot, comment: "Periodic snapshot. Grain: one row = one member x one household x one day; was_active = seen that day" do |t|
      t.integer :date_key, null: false
      t.string :user_key, null: false
      t.string :household_key, null: false
      t.boolean :was_active, null: false, default: false
    end
    add_index :fct_member_snapshot, %i[date_key user_key household_key], unique: true, name: "index_fct_member_snapshot_grain"

    create_table :fct_feature_use, comment: "Grain: one row = one household x one day x one feature used that day" do |t|
      t.integer :date_key, null: false
      t.string :household_key, null: false
      t.string :feature_key, null: false
      t.integer :uses, null: false, default: 0
    end
    add_index :fct_feature_use, %i[date_key household_key feature_key], unique: true, name: "index_fct_feature_use_grain"

    create_table :fct_reminder_day, comment: "Grain: one row = one day x one channel (email, web_push, in_app)" do |t|
      t.integer :date_key, null: false
      t.string :channel, null: false
      t.integer :sent, null: false, default: 0
      t.integer :failed, null: false, default: 0
      t.integer :resolved, null: false, default: 0
      t.integer :resent, null: false, default: 0
      t.integer :failed_no_device, null: false, default: 0
      t.integer :failed_refused, null: false, default: 0
      t.integer :failed_other, null: false, default: 0
    end
    add_index :fct_reminder_day, %i[date_key channel], unique: true
  end
end
