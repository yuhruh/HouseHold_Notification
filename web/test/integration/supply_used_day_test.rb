require "test_helper"

# The Used menu's "When? Today · Yesterday · Other day…" (Supplies::UsedDay): a Used you forgot to tap,
# saved on the day it happened, with what's left now still going down by the amount
class SupplyUsedDayTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    Categories::Seed.call(@home)
    sign_in_as users(:alex)
    # Days are the user's, as in the app (Localization)
    @zone_was = Time.zone
    Time.zone = users(:alex).time_zone.presence || User::DEFAULT_TIME_ZONE
    travel_to Time.zone.local(2027, 1, 1, 19, 0)
    # Like the user's list: a drink bought by the case, restocked on Dec 20, drunk one at a time since
    @drink = @home.supplies.create!(name: "可爾必思 500ml", kind: "food", unit: "bottle", level: 3, guess_days_per_unit: 1)
    travel_to(Time.zone.local(2026, 12, 1, 9)) { Supplies::RecordCount.call(@drink, 3, user: users(:alex)) }
    travel_to(Time.zone.local(2026, 12, 20, 18)) do
      Supplies::LogPurchase.call(@drink.reload, { quantity: 12, total_price: 300, purchased_on: Date.current, left_before: 3, product_name: "可爾必思 500ml" }, user: users(:alex))
    end
    travel_to(Time.zone.local(2026, 12, 28, 21)) { Supplies::RecordCount.used_one(@drink.reload, user: users(:alex), amount: 3) }
    @drink.reload
  end

  teardown { Time.zone = @zone_was }

  def use(**params)
    post household_supply_counts_path(@home, @drink), params: { used_one: 1, amount: 1, **params }, as: :turbo_stream
    @drink.reload
  end

  test "the menu asks When? with Today picked, and the day field can't go before the restock or past today" do
    get household_supplies_path(@home, tab: "all")
    assert_select "#row_supply_#{@drink.id} details form" do
      assert_select "[role=radiogroup] input[name=when]", 3
      assert_select "input[name=when][value=today][checked]"
      assert_select "input[name=day][type=date][min='2026-12-20'][max='2027-01-01']"
      assert_select "p", text: "什麼時候？"
      assert_select "label", text: "昨天"
    end
    form = css_select("#row_supply_#{@drink.id} details form").first
    assert_equal "請選 12月20日 或之後：你在 12月20日 補貨了。", form["data-used-pick-early-value"]
    assert_equal "記下：昨天用掉 __AMOUNT__", form["data-used-pick-save-yesterday-value"]
  end

  test "Yesterday saves the Used at midday yesterday: 12 → 11 now, and the ✓ line says yesterday" do
    assert_equal 12, @drink.level
    use(when: "yesterday")

    assert_response :success
    count = @drink.counts.order(:id).last
    assert_equal Time.zone.local(2026, 12, 31, 12), count.counted_at
    assert_equal 11, count.level
    assert_equal 11, @drink.level
    assert_match(/昨天：用掉 1 · 12 → 剩/, response.body)
  end

  test "Other day… with a date; the day of the restock goes just after it, not at midday before it" do
    use(when: "other", day: "2026-12-24")
    assert_equal Time.zone.local(2026, 12, 24, 12), @drink.counts.order(:id).last.counted_at
    assert_match(/12月24日：用掉 1 · /, response.body)

    use(when: "other", day: "2026-12-20")
    restock = @drink.purchases.sole.at
    assert_equal restock + 1.second, @drink.counts.order(:id).last.counted_at
    assert_equal 10, @drink.level
  end

  test "Used taps after the day each move down by the amount, and Undo on the ✓ line gives it back" do
    # Today's tap came first; yesterday's is remembered after it
    use
    today_tap = @drink.counts.order(:id).last
    assert_equal 11, today_tap.level

    use(when: "yesterday", amount: 2)
    yesterday_tap = @drink.counts.order(:id).last
    assert_equal 10, yesterday_tap.reload.level, "12 before it, 2 used"
    assert_equal 9, today_tap.reload.level, "one more after it"
    assert_equal 9, @drink.level
    assert_equal [ 15, 12, 10, 9 ], Supplies::Timeline.new(@drink).events.map(&:level_after).last(4)

    delete household_supply_count_path(@home, @drink, yesterday_tap), params: { line: 1 }, as: :turbo_stream
    assert_equal 11, today_tap.reload.level
    assert_equal 11, @drink.reload.level
  end

  test "a day before the restock, over 30 days back or in the future is refused, saying which day is allowed" do
    [ "2026-12-19", "2026-11-20", "2027-01-02", "not a day" ].each do |day|
      assert_no_difference -> { @drink.counts.count } do
        use(when: "other", day:)
      end
      assert_response :unprocessable_content
    end
    use(when: "other", day: "2026-12-19")
    assert_match(/請選 12月20日 或之後：你在 12月20日 補貨了。/, response.body)
    assert_equal 12, @drink.level
  end

  test "with no restock or count in the last 30 days, the 30 days are the limit" do
    fresh = @home.supplies.create!(name: "洗碗精", kind: "cleaning", unit: "bottle", level: 4, guess_days_per_unit: 20)
    travel_to(Time.zone.local(2026, 10, 1, 9)) { Supplies::RecordCount.call(fresh, 4, user: users(:alex)) }
    post household_supply_counts_path(@home, fresh), params: { used_one: 1, when: "other", day: "2026-12-01" }, as: :turbo_stream
    assert_response :unprocessable_content
    assert_match(/請選最近 30 天內的日期/, response.body)

    post household_supply_counts_path(@home, fresh), params: { used_one: 1, when: "other", day: "2026-12-02" }, as: :turbo_stream
    assert_response :success
    assert_equal 3, fresh.reload.level
  end

  test "Today, or no When? at all (an old page), is now, as before" do
    use(when: "today")
    assert_in_delta Time.current, @drink.counts.order(:id).last.counted_at, 1
    use
    assert_in_delta Time.current, @drink.counts.order(:id).last.counted_at, 1
    assert_equal 10, @drink.level
    assert_no_match(/今天：/, response.body)
  end
end
