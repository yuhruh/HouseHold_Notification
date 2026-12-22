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
    written = Rails.root.join("db/analytics/fct_feature_use.sql").read.scan(/'((?:bills|spending|vehicles)\.\w+)'/).flatten.uniq
    assert_equal W::FEATURES.keys.sort, written.sort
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
end
