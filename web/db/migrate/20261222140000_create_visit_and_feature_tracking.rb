# Step 2a of the analytics: the app records, on its own, visits to the public pages, the way a
# visitor came to sign up, and the features it kept no trace of (search, export, scan…). Raw rows
# here; Analytics::Warehouse turns them into fct_ tables every night and deletes page_visits and
# unfinished signup_journeys after 90 days. No IP address and no name is stored.
class CreateVisitAndFeatureTracking < ActiveRecord::Migration[8.1]
  def change
    # One row = one view of a public page by someone not signed in (not a bot, not a prefetch)
    create_table :page_visits do |t|
      t.date :visited_on, null: false
      t.string :page, null: false
      t.string :source, null: false
      t.string :device, null: false
      # HMAC(secret, day | IP | browser): counts one visitor once a day, can't be linked across days
      t.string :visitor_hash, null: false
      # Sent by the page when it's left (visit_controller.js): the browser's zone, seconds in view
      t.string :time_zone
      t.integer :seconds
      t.datetime :created_at, null: false
    end
    add_index :page_visits, :visited_on

    # One row = one browser's way to sign up, from its first public page (cookie "journey", 90 days)
    create_table :signup_journeys do |t|
      t.string :token, null: false
      t.string :source, null: false
      t.string :landing, null: false
      t.string :device, null: false
      t.string :time_zone
      t.datetime :first_seen_at, null: false
      t.datetime :features_at
      t.datetime :guide_at
      t.datetime :demo_at
      t.datetime :signup_view_at
      t.datetime :signed_up_at
      t.references :user, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.timestamps
    end
    add_index :signup_journeys, :token, unique: true
    add_index :signup_journeys, :first_seen_at

    # One row = one household x one day x one feature it used, for features with no other trace
    create_table :feature_uses do |t|
      t.references :household, null: false, foreign_key: true, index: false
      t.date :used_on, null: false
      t.string :feature_key, null: false
      t.integer :uses, null: false, default: 0
    end
    add_index :feature_uses, %i[household_id used_on feature_key], unique: true, name: "index_feature_uses_grain"

    # Where the person came from when they signed up (utm_source, the site before, invitation, direct)
    add_column :users, :signup_source, :string

    # The star schema's new tables
    add_column :fct_household_day, :supplies_bought, :integer, null: false, default: 0
    add_column :fct_household_day, :supplies_added, :integer, null: false, default: 0
    add_column :dim_feature, :from_history, :boolean, null: false, default: true

    create_table :dim_source do |t|
      t.string :source_key, null: false, index: { unique: true }
      t.string :kind, null: false
      t.timestamps
    end

    create_table :dim_country do |t|
      t.string :country_code, null: false, index: { unique: true }
      t.string :name, null: false
      t.timestamps
    end

    # Grain: one row = one visit to a public page
    create_table :fct_page_visit do |t|
      t.integer :date_key, null: false, index: true
      t.string :page, null: false
      t.string :source_key, null: false
      t.string :device, null: false
      t.string :country_code
      t.string :visitor_hash, null: false
      t.integer :seconds
    end

    # Grain: one row = one way to sign up (an accumulating snapshot: its steps fill in over time)
    create_table :fct_signup_journey do |t|
      t.string :journey_key, null: false, index: { unique: true }
      t.integer :first_date_key, null: false, index: true
      t.string :source_key, null: false
      t.string :landing, null: false
      t.string :device, null: false
      t.string :country_code
      t.boolean :saw_features, null: false, default: false
      t.boolean :saw_guide, null: false, default: false
      t.boolean :tried_demo, null: false, default: false
      t.boolean :viewed_signup, null: false, default: false
      t.integer :signed_up_date_key
      t.boolean :confirmed, null: false, default: false
      t.boolean :first_entry, null: false, default: false
      t.string :user_key
    end

    # Grain: one row = one person x one household x one day x one area they did something in
    create_table :fct_user_area_day do |t|
      t.integer :date_key, null: false
      t.string :user_key, null: false
      t.string :household_key, null: false
      t.string :area, null: false
    end
    add_index :fct_user_area_day, %i[date_key user_key household_key area], unique: true, name: "index_fct_user_area_day_grain"
  end
end
