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
  test "bills / my spending / both: the year card adds only your own spending, by kind; the choice keeps the filters" do
    travel_to Time.zone.local(2026, 12, 17, 12)
    alex, sam = users(:alex), users(:google_only)
    Record.where(household: @home).delete_all # the setup's bill is in the real current year
    water = @home.categories.find_by!(name_zh: "水費")
    @home.records.create!(record_type: "expense", category: water, period: Period.parse(2026, "1月-2月"), amount_required: 580, amount_paid: 580, paid_on: Date.new(2026, 1, 20))
    [ alex, sam ].each { SpendingKind.seed_for(it, @home) }
    kind = ->(user, name) { @home.spending_kinds.find_by!(user:, name_zh: name) }
    @home.spendings.create!(user: alex, kind: kind.(alex, "餐飲"), spent_on: Date.new(2026, 12, 16), amount: 150)
    @home.spendings.create!(user: alex, kind: kind.(alex, "剪髮"), spent_on: Date.new(2026, 3, 1), amount: 50)
    @home.spendings.create!(user: sam, kind: kind.(sam, "餐飲"), spent_on: Date.new(2026, 12, 16), amount: 9_999)
    sign_in_as alex

    get household_dashboard_path(@home, year: 2026)
    assert_select "[data-analysis-year]", text: /2026 已繳.*NT\$580/m
    assert_select "[data-spending-view][role=radiogroup] a[role=radio]", 3
    assert_select "#analysis_year [data-spending-view]", 0, "Count sits by Count Spending, not in the year card"
    assert_select "[data-analysis-year=bills] a[data-turbo-frame=drilldown].bg-blue-500" # the blue bar under the number
    assert_select "[data-analysis-year=bills]", text: /帳單 NT\$580/
    assert_select "section[data-bills-to-handle]", text: /待處理帳單/ do
      assert_select "li a[data-analysis-tile]", 3
    end
    assert_select "a[data-view=bills][aria-checked=true]", "帳單"
    assert_select "a[data-view=both][aria-checked=false][href=?]", household_dashboard_path(@home, year: 2026, spending: "both"), "帳單 + 我的花費"
    assert_select "a[data-view=mine][href=?]", household_dashboard_path(@home, year: 2026, spending: "mine"), "我的花費"
    assert_select "[data-my-spending]", 0
    assert_select "[data-year-spending]", 0

    get household_dashboard_path(@home, year: 2026, mode: "period", spending: "1") # the old switch's link: Both
    assert_select "[data-analysis-year]", text: /2026 總花費.*NT\$780.*帳單 NT\$580 · 74%.*我的花費 NT\$200 · 26%/m
    assert_select "[data-year-total]", "NT$780"
    assert_select "a[data-view=both][aria-checked=true]"
    assert_select "a[data-view=bills][href=?]", household_dashboard_path(@home, year: 2026, mode: "period", spending: "bills")
    assert_select "a[data-year-spending].bg-violet-600[href=?]", household_dashboard_path(@home, year: 2026, mode: "period", spending: "1", kinds: "1", anchor: "my_spending")
    assert_select "[data-my-spending].hidden", text: /2026 我的花費 · NT\$200.*餐飲.*NT\$150.*剪髮.*NT\$50/m
    assert_select "[data-my-spending] a[href=?]", household_spendings_path(@home, month: "2026-12")
    assert_select "a[aria-current=true][href*='spending=both']", text: "依帳單期間"
    assert_select "input[type=hidden][name=spending][value=both]"
    assert_no_match(/9,999/, response.body, "another member's spending never shows")
    monthly = JSON.parse(css_select("[data-controller=chart]").first["data-chart-option-value"])
    mine = monthly["series"].find { it["name"] == "我的花費" }
    assert_equal 150.0, mine["data"][11]["value"]
    assert_equal household_spendings_path(@home, month: "2026-12"), mine["data"][11]["url"]
    assert_equal "#7c3aed", mine["itemStyle"]["color"], "my spending is purple"
    assert_select "h2", text: "水費、電費、瓦斯費"

    # My spending: only yours; the bill charts are hidden
    get household_dashboard_path(@home, year: 2026, spending: "mine")
    assert_select "[data-analysis-year=mine]", text: /2026 我的花費.*NT\$200.*餐飲 NT\$150/m
    assert_select "[data-year-total]", "NT$200"
    assert_select "a[data-view=mine][aria-checked=true]"
    assert_select "[data-bills-to-handle]", 0, "To Pay, Overdue and Coming Up are bills: hidden with My spending"
    assert_select "[data-year-row] section[data-my-spending]", text: /餐飲.*剪髮/m
    assert_select "h2", text: "我的每月花費"
    %w[水費、電費、瓦斯費 帳單期間比較 依付款方式 各類別帳單金額分布].each { assert_select "h2", text: it, count: 0 }
    monthly = JSON.parse(css_select("[data-controller=chart]").first["data-chart-option-value"])
    assert_equal [ "我的花費" ], monthly["series"].map { it["name"] }
    categories = JSON.parse(css_select("[data-controller=chart]").last["data-chart-option-value"])
    assert_equal [ "剪髮 · 我的花費", "餐飲 · 我的花費" ], categories["yAxis"]["data"]

    get household_dashboard_path(@home, year: 2026, spending: "1", kinds: "1")
    assert_select "section[data-my-spending].fixed"
    assert_select "a[aria-label='關閉'][href=?]", household_dashboard_path(@home, year: 2026, spending: "1")

    get household_dashboard_path(@home, year: 2026, spending: "1", host: "evil.example", only_path: "false", protocol: "https")
    assert_select "a[data-view=bills][href=?]", household_dashboard_path(@home, year: 2026, spending: "bills")
    assert_no_match(/evil\.example/, response.body, "only the page's own filters are carried over")

    get household_dashboard_path(@home, year: 2026, spending: "mine", type: "tax")
    assert_select "[data-view=mine][aria-disabled=true]"
    assert_select "[data-view=both][aria-disabled=true]"
    assert_select "[data-analysis-year=bills]", text: /2026 已繳/
    assert_select "[data-spending-view] ~ p", text: "我的花費只在「全部類型」時計入"
    assert_select "[data-analysis-tile]", 3, "a type filter counts bills: the tiles stay"
  end
  test "To Pay, Overdue and Coming Up on Analysis are the Bills tabs' own numbers, not every unpaid bill" do
    travel_to Time.zone.local(2026, 12, 18, 12)
    Record.where(household: @home).delete_all
    gas, power = %w[瓦斯費 電費].map { @home.categories.find_by!(name_zh: it) }
    ac = @home.categories.find_by!(name_zh: "冷氣清洗")
    bill = ->(category, months, due_on, amount, type: "expense") do
      @home.records.create!(record_type: type, category:, period: Period.parse(2026, months), due_on:, amount_required: amount)
    end
    # Like the screenshot: gas and power due soon, an upkeep bill due soon, one due in 45 days, one waiting
    bill.(gas, "9月-10月", Date.new(2026, 12, 21), 416)
    bill.(power, "9月-10月", Date.new(2026, 12, 28), 3_257)
    bill.(ac, "12月", Date.new(2026, 12, 30), 1_500, type: "maintenance")
    bill.(power, "11月-12月", Date.new(2027, 2, 1), 2_900)
    bill.(@home.categories.find_by!(name_zh: "水費"), "11月-12月", nil, nil)
    assert_equal 5, @home.records.where(settled: false).count, "five bills not paid yet"
    sign_in_as users(:alex)

    get household_pending_path(@home)
    badge = ->(label) { css_select("nav a").find { it.text.include?(label) }&.css("span")&.last&.text.to_i }
    to_pay, coming_up = badge.("待繳"), badge.("即將到來")
    assert_equal [ 3, 2 ], [ to_pay, coming_up ]

    get household_dashboard_path(@home, year: 2026)
    assert_select "a[data-analysis-tile=to_pay][href=?]", household_pending_path(@home), text: /#{to_pay}/
    assert_select "a[data-analysis-tile=overdue]", text: /0/
    assert_select "a[data-analysis-tile=coming_up][href=?]", household_coming_up_path(@home), text: /#{coming_up}/
    assert_select "a[data-analysis-tile]", text: /5/, count: 0

    travel_to Time.zone.local(2026, 12, 22, 12) # gas is now a day late
    get household_dashboard_path(@home, year: 2026)
    assert_select "a[data-analysis-tile=overdue]", text: /1/
    assert_select "a[data-analysis-tile=to_pay]", text: /3/
  end
end
