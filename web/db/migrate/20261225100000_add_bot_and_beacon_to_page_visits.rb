# Visits from bots are kept, marked bot, so Stats can show how many (they never count as visitors).
# A page reports back with a beacon_key it was given; a page opened from a prefetch has no row until
# its first report, which creates it. signup_journeys.reported_at: a page of that journey reported
# back, so a browser ran it. fct_*.is_bot: what Stats leaves out of visitors and the funnel.
class AddBotAndBeaconToPageVisits < ActiveRecord::Migration[8.1]
  def change
    add_column :page_visits, :bot, :boolean, default: false, null: false
    add_column :page_visits, :beacon_key, :string
    add_index :page_visits, :beacon_key, unique: true
    add_column :signup_journeys, :reported_at, :datetime
    add_column :fct_page_visit, :is_bot, :boolean, default: false, null: false
    add_column :fct_signup_journey, :is_bot, :boolean, default: false, null: false

    reversible do |dir|
      # A journey whose page sent a time zone reported back
      dir.up { execute "UPDATE signup_journeys SET reported_at = first_seen_at WHERE time_zone IS NOT NULL" }
    end
  end
end
