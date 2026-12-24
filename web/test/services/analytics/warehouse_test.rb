require "test_helper"

class Analytics::WarehouseTest < ActiveSupport::TestCase
  W = Analytics::Warehouse
  DAY = Date.new(2026, 12, 21)

  setup do
    travel_to Time.find_zone("Asia/Taipei").local(2026, 12, 21, 10)
    @home = households(:home)
    Categories::Seed.call(@home)
    @water = @home.categories.find_by!(name_zh: "水費")
    SpendingKind.seed_for(users(:alex), @home)
  end

  def add_bill(title = "水費", due_on: nil, paid_on: nil, household: @home, category: @water)
    record = household.records.create!(record_type: "expense", category:, title:, period: Period.parse(2026, "1月-2月"))
    record.update_columns(due_on:, paid_on:)
    record
  end

  def add_spending(household: @home, user: users(:alex))
    household.spendings.create!(user:, kind: household.spending_kinds.first, spent_on: Date.current, amount: 120)
  end

  def home_day = Analytics::FctHouseholdDay.find_by!(date_key: 20261221, household_key: W.key(:household, @home.id))

  test "counts one household's day: bills added and paid on time or late, spending" do
    add_bill("A")
    add_bill("B", due_on: DAY, paid_on: DAY)
    add_bill("C", due_on: DAY - 3, paid_on: DAY)
    add_bill("D", paid_on: DAY) # no due date: on time
    2.times { add_spending }

    counts = W.build(DAY, DAY)

    row = home_day
    assert_equal 4, row.bills_added
    assert_equal 0, row.bills_imported
    assert_equal 2, row.bills_paid_on_time
    assert_equal 1, row.bills_paid_late
    assert_equal 2, row.spendings_added
    assert_equal 1, counts["fct_household_day"]
  end

  test "no name, title or id leaves the app's tables: households and people appear only by key" do
    add_bill
    W.build(DAY, DAY)

    %w[dim_household dim_user fct_household_day fct_feature_use fct_member_snapshot].each do |table|
      columns = ActiveRecord::Base.connection.columns(table).map(&:name)
      assert_empty columns & %w[household_id user_id name title email_address display_name], table
    end
    key = home_day.household_key
    assert_match(/\A\h{16}\z/, key)
    assert_not_includes key, @home.id.to_s
  end

  test "the key the SQL computes is the one the dimension has, so facts join their dimension" do
    add_bill
    W.build(DAY, DAY)

    assert Analytics::DimHousehold.exists?(household_key: home_day.household_key)
    dim = Analytics::DimHousehold.find_by!(household_key: W.key(:household, @home.id))
    assert_equal 2, dim.member_count
    assert_equal "TW", dim.country_code
    assert_not dim.is_demo
  end

  test "running a day twice gives the same rows, and a deleted bill leaves the count" do
    add_bill("A")
    bill = add_bill("B")
    W.build(DAY, DAY)
    W.build(DAY, DAY)
    assert_equal 1, Analytics::FctHouseholdDay.where(date_key: 20261221).count
    assert_equal 2, home_day.bills_added

    bill.destroy!
    W.build(DAY, DAY)
    assert_equal 1, home_day.bills_added
  end

  test "a day with nothing left has no row after it's rebuilt" do
    bill = add_bill
    W.build(DAY, DAY)
    bill.destroy!
    W.build(DAY, DAY)

    assert_not Analytics::FctHouseholdDay.exists?(date_key: 20261221)
  end

  test "building some days leaves the other days alone" do
    add_bill
    W.build(DAY, DAY)
    travel_to Time.find_zone("Asia/Taipei").local(2026, 12, 22, 10) do
      add_bill("Next")
      W.build(DAY + 1, DAY + 1)
    end

    assert_equal [ 20261221, 20261222 ], Analytics::FctHouseholdDay.order(:date_key).pluck(:date_key)
  end

  test "days are Taipei days: a bill added at 00:30 Taipei is that day, not the UTC day before" do
    travel_to(Time.find_zone("Asia/Taipei").local(2026, 12, 21, 0, 30)) { add_bill }
    W.build(DAY - 1, DAY)

    assert_equal [ 20261221 ], Analytics::FctHouseholdDay.pluck(:date_key)
  end

  test "households with a demo member are left out" do
    demo = users(:newbie)
    demo.update!(demo: true)
    sandbox = Household.create!(name: "Demo")
    sandbox.memberships.create!(user: demo, role: "owner")
    SpendingKind.seed_for(demo, sandbox)
    add_spending(household: sandbox, user: demo)
    add_spending

    W.build(DAY, DAY)

    assert_equal [ W.key(:household, @home.id) ], Analytics::FctHouseholdDay.pluck(:household_key)
    assert Analytics::DimHousehold.find_by!(household_key: W.key(:household, sandbox.id)).is_demo
    assert Analytics::DimUser.find_by!(user_key: W.key(:user, demo.id)).is_demo
  end

  test "feature uses by area, each key in dim_feature" do
    add_bill
    2.times { add_spending }
    W.build(DAY, DAY)

    uses = Analytics::FctFeatureUse.where(date_key: 20261221).pluck(:feature_key, :uses).to_h
    assert_equal({ "bills.add" => 1, "spending.add" => 2 }, uses)
    assert_equal %w[bills spending], Analytics::DimFeature.where(feature_key: uses.keys).order(:area).pluck(:area)
    assert_equal W::FEATURES.keys.sort, Analytics::DimFeature.order(:feature_key).pluck(:feature_key)
  end

  test "every feature key the SQL can write is a dim_feature" do
    written = Rails.root.join("db/analytics/fct_feature_use.sql").read.scan(/'((?:bills|spending|vehicles|supplies)\.\w+)'/).flatten.uniq
    assert_equal W::FEATURES.keys.sort, (written + FeatureUse::KEYS).sort
    assert_empty written & FeatureUse::KEYS, "a feature is counted from history or as it happens, not both"
    assert_equal FeatureUse::KEYS.sort, Analytics::DimFeature.tap { W.refresh_dimensions(DAY, DAY) }.where(from_history: false).pluck(:feature_key).sort
  end

  test "reminders per day and channel, with why they failed read from the English errors" do
    alex, sam = users(:alex), users(:google_only)
    deliver = ->(user, channel, status, error = nil, addition: false) {
      ReminderDelivery.create!(household: @home, user:, channel:, run_on: DAY, status:, error:, addition:)
    }
    deliver.(alex, "email", "sent")
    deliver.(alex, "web_push", "failed", "Web Push: #{I18n.t("reminders.push.no_device", locale: :en)}")
    deliver.(sam, "web_push", "failed", I18n.t("reminders.push.refused", locale: :en, device: "Android · Chrome", date: "Dec 21"))
    deliver.(sam, "email", "failed", "Net::SMTPFatalError", addition: true)

    W.build(DAY, DAY)

    push = Analytics::FctReminderDay.find_by!(date_key: 20261221, channel: "web_push")
    assert_equal [ 0, 2, 1, 1, 0 ], [ push.sent, push.failed, push.failed_no_device, push.failed_refused, push.failed_other ]
    email = Analytics::FctReminderDay.find_by!(date_key: 20261221, channel: "email")
    assert_equal [ 1, 1, 1 ], [ email.sent, email.failed, email.failed_other ]
  end

  test "the snapshot marks who was seen today, and a later run doesn't unmark them" do
    session = Session.create!(user: users(:alex))
    Session.create!(user: users(:google_only)).update_column(:last_seen_at, 3.days.ago)

    W.snapshot(DAY)
    rows = Analytics::FctMemberSnapshot.where(date_key: 20261221)
    alex_home = rows.find_by!(user_key: W.key(:user, users(:alex).id), household_key: W.key(:household, @home.id))
    sam_home = rows.find_by!(user_key: W.key(:user, users(:google_only).id), household_key: W.key(:household, @home.id))
    assert alex_home.was_active
    assert_not sam_home.was_active
    assert_equal 3, rows.count, "one row per membership: Alex at home, Sam at home and at Parents"

    session.update_column(:last_seen_at, 2.days.ago)
    W.snapshot(DAY)
    assert alex_home.reload.was_active
  end

  test "a time zone becomes its country" do
    assert_equal "TW", W.country("Asia/Taipei")
    assert_equal "ES", W.country("Europe/Madrid")
    assert_equal "ES", W.country("Atlantic/Canary")
    assert_nil W.country("Etc/UTC")
    { "America/Toronto" => "CA", "Asia/Yangon" => "MM", "Asia/Bangkok" => "TH", "Asia/Singapore" => "SG",
      "Africa/Lagos" => "NG", "Asia/Riyadh" => "SA", "Europe/Helsinki" => "FI" }.each { |zone, code| assert_equal code, W.country(zone), zone }
  end

  # Browsers still send old names (Chrome says Asia/Calcutta for India): they count, not as Unknown
  test "an old time zone name becomes today's zone's country" do
    { "Asia/Calcutta" => "IN", "Asia/Saigon" => "VN", "Asia/Katmandu" => "NP", "Europe/Kiev" => "UA",
      "America/Buenos_Aires" => "AR", "America/Indianapolis" => "US" }.each { |zone, code| assert_equal code, W.country(zone), zone }
    assert_nil W.country("UTC")
    assert_nil W.country("Iceland"), "a bare name isn't a browser's"

    PageVisit.create!(visited_on: DAY, page: "home", source: "direct", device: "phone", visitor_hash: "v1", time_zone: "Asia/Calcutta")
    W.build(DAY, DAY)
    assert_equal "IN", Analytics::FctPageVisit.sole.country_code
  end

  test "the rake tasks build, backfill and snapshot" do
    Rails.application.load_tasks unless Rake::Task.task_defined?("analytics:build")
    add_bill
    out, = capture_io do
      Rake::Task["analytics:backfill"].reenable
      Rake::Task["analytics:backfill"].invoke
      Rake::Task["analytics:snapshot"].reenable
      Rake::Task["analytics:snapshot"].invoke
    end
    assert_match(/fct_household_day\s+1 rows/, out)
    assert_match(/members snapshot 2026-12-21/, out)
    assert Analytics::DimDate.exists?(date_key: 20261221)
  end

  test "the nightly job rebuilds the last 35 days up to yesterday" do
    travel_to(Time.find_zone("Asia/Taipei").local(2026, 12, 1, 10)) { add_bill("Old") }
    add_bill("Today")
    AnalyticsNightlyJob.perform_now

    assert_equal [ 20261201 ], Analytics::FctHouseholdDay.pluck(:date_key), "today waits for tomorrow night"
    assert Analytics::DimDate.exists?(date_key: 20261116), "35 days: 11/16 … 12/20"
    assert_not Analytics::DimDate.exists?(date_key: 20261115)
  end

  def add_supply(user: users(:alex))
    @home.supplies.create!(name: "Lux", unit: "bottle", level: 1, category: SupplyCategory.named(@home, "洗髮精"), created_by: user)
  end

  def visit!(day: DAY, page: "home", source: "direct", zone: nil, seconds: nil, visitor: "v1")
    PageVisit.create!(visited_on: day, page:, source:, device: "phone", visitor_hash: visitor, time_zone: zone, seconds:)
  end

  test "supplies: items added in the household's day and its features, counted from history" do
    2.times { add_supply }
    W.build(DAY, DAY)

    assert_equal 2, home_day.supplies_added
    assert_equal({ "supplies.add" => 2 }, Analytics::FctFeatureUse.where(date_key: 20261221).pluck(:feature_key, :uses).to_h)
  end

  test "features counted as they happen join those from history, demo households left out" do
    FeatureUse.count!(@home, "spending.find")
    FeatureUse.count!(@home, "spending.find")
    FeatureUse.count!(@home, "supplies.scan")
    assert_raises(ArgumentError) { FeatureUse.count!(@home, "spending.nope") }
    users(:alex).update!(demo: true)
    Current.session = users(:alex).sessions.create!
    FeatureUse.count!(@home, "spending.find")
    Current.session = nil
    users(:alex).update!(demo: false)

    W.build(DAY, DAY)
    assert_equal({ "spending.find" => 2, "supplies.scan" => 1 }, Analytics::FctFeatureUse.where(date_key: 20261221).pluck(:feature_key, :uses).to_h.except("bills.add"))
  end

  test "one row per person, household, day and area: who uses which areas" do
    add_spending
    add_spending
    add_supply(user: users(:google_only))
    W.build(DAY, DAY)

    rows = Analytics::FctUserAreaDay.where(date_key: 20261221).pluck(:user_key, :area).sort
    assert_equal [ [ W.key(:user, users(:alex).id), "spending" ], [ W.key(:user, users(:google_only).id), "supplies" ] ].sort, rows
    assert_equal [ W.key(:household, @home.id) ], Analytics::FctUserAreaDay.distinct.pluck(:household_key)
  end

  test "page visits: their country from the time zone, nothing else that points to a person" do
    visit!(zone: "Europe/Madrid", seconds: 40)
    visit!(page: "features", source: "google.com", visitor: "v2")
    counts = W.build(DAY, DAY)

    assert_equal 2, counts["fct_page_visit"]
    madrid = Analytics::FctPageVisit.find_by!(seconds: 40)
    assert_equal [ 20261221, "home", "direct", "ES" ], [ madrid.date_key, madrid.page, madrid.source_key, madrid.country_code ]
    assert_nil Analytics::FctPageVisit.find_by!(visitor_hash: "v2").country_code
    assert_equal({ "direct" => "direct", "google.com" => "search" }, Analytics::DimSource.pluck(:source_key, :kind).to_h)
    assert_equal "Spain", Analytics::DimCountry.find_by!(country_code: "ES").name
    assert_empty Analytics::FctPageVisit.column_names & %w[ip_address time_zone user_id journey_token]
  end

  test "rebuilding old days keeps the visit facts page_visits no longer has" do
    old = W.today - W::KEEP_DAYS - 5
    visit!(day: old)
    travel_to(old.in_time_zone(W::ZONE) + 1.day) { W.build(old, old) }
    assert_equal 1, Analytics::FctPageVisit.where(date_key: W.date_key(old)).count
    assert_equal 1, W.prune["page_visits"]

    W.build(old, DAY)
    assert_equal 1, Analytics::FctPageVisit.where(date_key: W.date_key(old)).count
  end

  test "a way to sign up is one row whose steps only fill in, and stays when its journey is deleted" do
    journey = SignupJourney.create!(token: "t1", source: "linkedin", landing: "home", device: "phone", first_seen_at: Time.current,
      features_at: Time.current, time_zone: "Asia/Taipei")
    W.build(DAY, DAY)
    row = Analytics::FctSignupJourney.sole
    assert_equal [ 20261221, "linkedin", "TW", true, nil, nil ], [ row.first_date_key, row.source_key, row.country_code, row.saw_features, row.signed_up_date_key, row.user_key ]

    journey.update!(features_at: nil, signup_view_at: Time.current)
    journey.signed_up!(users(:newbie))
    W.build(DAY, DAY)
    row.reload
    assert row.saw_features, "a step never empties"
    assert row.viewed_signup
    assert_equal 20261221, row.signed_up_date_key
    assert_equal W.key(:user, users(:newbie).id), row.user_key
    assert_equal "linkedin", users(:newbie).reload.signup_source

    users(:newbie).destroy!
    assert_not SignupJourney.exists?(journey.id), "the journey goes with the account"
    W.build(DAY, DAY)
    assert_equal 1, Analytics::FctSignupJourney.count
  end

  test "prune deletes visits and unfinished journeys after 90 days, keeps the ones that signed up" do
    old = W.today - W::KEEP_DAYS - 1
    visit!(day: old)
    visit!
    SignupJourney.create!(token: "old", source: "direct", landing: "home", device: "phone", first_seen_at: old.in_time_zone(W::ZONE))
    SignupJourney.create!(token: "new", source: "direct", landing: "home", device: "phone", first_seen_at: Time.current)
    done = SignupJourney.create!(token: "done", source: "direct", landing: "home", device: "phone", first_seen_at: old.in_time_zone(W::ZONE), user: users(:newbie))

    assert_equal({ "page_visits" => 1, "signup_journeys" => 1 }, W.prune)
    assert_equal %w[done new], SignupJourney.order(:token).pluck(:token)
    assert done.reload
  end

  test "places: a site's names count as one" do
    { "linkedin" => "linkedin", "lnkd.in" => "linkedin", "linkedin.com" => "linkedin", "com.linkedin.android" => "linkedin",
      "line.me" => "line", "liff.line.me" => "line", "jp.naver.line.android" => "line", "lm.facebook.com" => "facebook",
      "t.co" => "x", "google.com.tw" => "google", "example.org" => "example.org", "portfolio" => "portfolio", "direct" => "direct" }.each do |source, place|
      assert_equal place, W.place(source), source
    end
  end

  test "sources: search, social, a site, a campaign, or as they are" do
    { "google.com" => "search", "lm.facebook.com" => "social", "t.co" => "social", "linkedin" => "social", "line.me" => "social",
      "example.org" => "referral", "portfolio" => "campaign", "direct" => "direct", "invitation" => "invitation" }.each do |source, kind|
      assert_equal kind, W.source_kind(source), source
    end
  end
end
