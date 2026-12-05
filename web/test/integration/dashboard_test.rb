require "test_helper"

class DashboardTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    Categories::Seed.call(@home)
    water = @home.categories.find_by!(name_zh: "水費")
    @home.records.create!(record_type: "expense", category: water, period: Period.parse(Date.current.year, "1月-2月"),
      amount_required: 580, amount_paid: 580, paid_on: Date.new(Date.current.year, 1, 20))
  end

  test "every member sees the dashboard; a drill-down frame lists the records with the clicked total" do
    sign_in_as users(:google_only) # viewer
    get household_dashboard_path(@home)
    assert_response :success
    assert_select "[data-controller=chart]", 6
    assert_select "h2", text: "帳單期間比較"
    assert_select "a[aria-current=true]", text: "時間軸"
    assert_select "details summary", text: "以表格檢視"
    assert_select "select[name=year] option[value=all]", "全部年度"

    get household_dashboard_path(@home, year: "all")
    assert_response :success
    assert_select "select[name=year] option[selected][value=all]"
    assert_select "p", text: "全部年度已繳"
    assert_select "h2", text: "每年支出（依類型）"

    all_paid = drilldown_household_dashboard_path(@home, mode: "paid", year: "all", currency: "TWD")
    assert_select "a[href=?][data-turbo-frame=drilldown]", all_paid, /全部年度已繳/
    get all_paid
    assert_select "turbo-frame#drilldown td#drilldown-total", "NT$580"
    assert_select "turbo-frame#drilldown h2", /全部年度/

    get household_dashboard_path(@home)
    assert_select "a[href=?][data-turbo-frame=drilldown]", drilldown_household_dashboard_path(@home, mode: "paid", year: Date.current.year, currency: "TWD"), /已繳/

    get drilldown_household_dashboard_path(@home, mode: "period", year: Date.current.year, currency: "TWD", month: 2)
    assert_response :success
    assert_select "turbo-frame#drilldown td#drilldown-total", "NT$290"
    assert_select "turbo-frame#drilldown a", "水費"
    # On a phone a card per record, with the total under them
    assert_select "turbo-frame#drilldown ul.sm\\:hidden li a", "水費"
    assert_select "turbo-frame#drilldown p.sm\\:hidden", /NT\$290/
    # A bill split across periods shows its share with the full amount under it; only these columns
    assert_select "turbo-frame#drilldown th", 5
    assert_select "turbo-frame#drilldown td span", /共 NT\$580/
    assert_select "turbo-frame#drilldown li span", /共 NT\$580/
  end

  test "other households' records never appear" do
    sign_in_as users(:newbie)
    get household_dashboard_path(@home)
    assert_response :not_found
  end

  test "card discounts: a folded line under the totals lists the discounted bills; the utility trend marks them" do
    water = @home.categories.find_by!(name_zh: "水費")
    year = Date.current.year
    discounted = @home.records.create!(record_type: "expense", category: water, period: Period.parse(year, "3月-4月"),
      amount_required: 550, amount_paid: 450, amount_discount: 100, paid_on: Date.new(year, 5, 5))
    sign_in_as users(:alex)
    get household_dashboard_path(@home)
    assert_select "details#card_discounts:not([open]) summary", text: /#{year} 年刷卡折抵.*折抵 NT\$100 · 1 筆/m
    assert_select "details#card_discounts a[href=?]", household_record_path(@home, discounted), text: /NT\$550 → NT\$450.*折抵 NT\$100/m
    option = JSON.parse(css_select("[data-controller=chart]")[1]["data-chart-option-value"])
    # By billing period (the trend's default) the 550 bill is 275 in March and 275 in April, 50 off each
    points = option["series"].find { |s| s["name"] == water.name }["data"]
    assert_equal [ nil, nil, "emptyCircle", "emptyCircle", nil ], points.first(5).map { |p| p["symbol"] }
    point = points[3]
    assert_equal [ 275.0, "刷卡折抵 NT$50 · 實付 NT$225" ], point.values_at("value", "note")
    assert_equal "bill", point.dig("filters", "basis")

    get drilldown_household_dashboard_path(@home, **point["filters"].symbolize_keys)
    assert_select "#drilldown-total", "NT$275"

    get household_dashboard_path(@home, year: year - 1)
    assert_select "details#card_discounts", 0
  end

  test "card discounts with kinds: the open line adds up each kind first, then tags each bill" do
    water = @home.categories.find_by!(name_zh: "水費")
    year = Date.current.year
    [ [ "1月", 100, "LINE Points" ], [ "2月", 50, "LINE Points" ], [ "3月", 80, "Pi 幣" ], [ "4月", 20, nil ] ].each_with_index do |(months, off, kind), i|
      @home.records.create!(record_type: "expense", category: water, period: Period.parse(year, months),
        amount_required: 500, amount_paid: 500 - off, amount_discount: off, discount_kind: kind, paid_on: Date.new(year, 5, i + 1))
    end
    sign_in_as users(:alex)
    get household_dashboard_path(@home)
    assert_select "details#card_discounts dl dt" do |kinds|
      assert_equal [ "LINE Points", "Pi 幣", "不分類" ], kinds.map { it.text.strip }
    end
    assert_select "details#card_discounts dl dd", text: "NT$150 · 2 筆"
    assert_select "details#card_discounts li span.rounded-md", text: "Pi 幣"
  end
end
