require "test_helper"

# "✓ Last used: Rita · 2 bottles · Jan 01" above an item's buttons (supply_last_used): the newest Used, by
# the day it happened, and who tapped it, so anyone at home can tell whether it was logged
class SupplyLastUsedTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    Categories::Seed.call(@home)
    sign_in_as users(:alex)
    @zone_was = Time.zone
    Time.zone = "Asia/Taipei"
    travel_to Time.zone.local(2027, 1, 2, 20, 0)
    # Like the user's list: coffee by the bottle, the cloths by the pack, one item never used yet
    @coffee = add("Coffee", "bottle", 5)
    @cloths = add("地板濕拖巾", "pack", 2)
    @rice = add("Rice", "bag", 1)
  end

  teardown { Time.zone = @zone_was }

  def add(name, unit, level)
    @home.supplies.create!(name:, unit:, level:, level_at: 5.days.ago, guess_days_per_unit: 3).tap do |supply|
      travel_to(5.days.ago) { Supplies::RecordCount.call(supply, level, user: users(:alex)) }
    end
  end

  def line(supply, kind = :row) = css_select("##{kind}_supply_#{supply.id} [data-last-used]").map { it.text.squish }

  test "each row says the newest Used, who tapped it and the day; an item never used says nothing" do
    travel_to(Time.zone.local(2026, 12, 30, 9)) { Supplies::RecordCount.used_one(@coffee.reload, user: users(:alex)) }
    travel_to(Time.zone.local(2027, 1, 1, 21)) { Supplies::RecordCount.used_one(@coffee.reload, user: users(:google_only), amount: 2) }
    Supplies::RecordCount.used_one(@cloths.reload, user: users(:alex))

    get household_supplies_path(@home, tab: "all")
    # Shown twice in the row's markup: above the buttons on a phone, under them on a computer
    assert_equal [ "最近一次用掉：Sam · 2 瓶 · 1月1日" ] * 2, line(@coffee)
    assert_equal [ "最近一次用掉：Alex · 1 包 · 1月2日" ] * 2, line(@cloths)
    assert_empty line(@rice)
  end

  test "in English; a Used saved for a past day with When? shows that day, and a count isn't a Used" do
    users(:alex).update!(locale: "en")
    Supplies::RecordCount.used_one(@coffee.reload, user: users(:alex))
    post household_supply_counts_path(@home, @coffee), params: { used_one: 1, amount: 3, when: "other", day: "2026-12-31" }, as: :turbo_stream
    Supplies::RecordCount.call(@cloths.reload, 2, user: users(:alex))

    get household_supplies_path(@home, tab: "all")
    assert_equal "Last used: Alex · 1 bottle · Jan 02", line(@coffee).first, "the newest by when it happened, not when it was saved"
    assert_empty line(@cloths)
  end

  test "the To Buy card shows it too, and the reply to Used replaces it with the new one" do
    Supplies::RecordCount.used_one(@rice.reload, user: users(:google_only))
    get household_supplies_path(@home, tab: "to_buy")
    assert_equal [ "最近一次用掉：Sam · 1 袋 · 1月2日" ], line(@rice, :card)

    post household_supply_counts_path(@home, @rice), params: { used_one: 1 }, as: :turbo_stream
    assert_match(/最近一次用掉：<\/span>.*Alex.*1 袋.*1月2日/, response.body)
  end
end
