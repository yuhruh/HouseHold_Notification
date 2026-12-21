require "test_helper"
require "csv"

# Spending › Export: all your spending, a year or some months as a CSV; Find › Download these: exactly
# what Find found. Only ever your own
class SpendingExportsTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    @alex = users(:alex)
    travel_to Time.zone.local(2026, 12, 17, 12)
    SpendingKind.seed_for(@alex, @home)
    @food = @home.spending_kinds.find_by!(user: @alex, name_zh: "餐飲")
    @card = @home.payment_methods.create!(name: "信用卡", kind: "card", last4: "1234", user: users(:alex))
    add(Date.new(2019, 9, 21), 180, "牛肉麵", memo: "和同事", method: @card)
    add(Date.new(2019, 1, 5), 120.5, "早餐")
    add(Date.new(2025, 3, 2), 65, "=SUM(A1)")
    add(Date.new(2026, 12, 16), 280, "晚餐")
    sam = users(:google_only)
    SpendingKind.seed_for(sam, @home)
    @home.spendings.create!(user: sam, kind: @home.spending_kinds.find_by!(user: sam, name_zh: "餐飲"), spent_on: Date.new(2026, 12, 16), amount: 999, note: "Sam's")
    sign_in_as @alex
  end

  def add(day, amount, note, memo: nil, method: nil)
    @home.spendings.create!(user: @alex, kind: @food, spent_on: day, amount:, note:, memo:, payment_method: method)
  end

  def csv_rows = CSV.parse(response.body.delete_prefix("\uFEFF"))

  test "the page: Export beside Import with each month's count; the sheet starts on All" do
    get household_spendings_path(@home)
    assert_select "a[data-spending-export-button][href=?]", household_spending_export_path(@home)
    assert_select "dialog[data-spending-export-sheet] input[name=pick][value=all][checked]"
    assert_select "dialog[data-spending-export-sheet] input[name=pick][value='2019']"
    counts = JSON.parse(css_select("[data-spending-export-counts-value]").first["data-spending-export-counts-value"])
    assert_equal({ "2019-01" => 1, "2019-09" => 1, "2025-03" => 1, "2026-12" => 1 }, counts, "only your own")
    assert_select "dialog [data-spending-export-target=line]", text: /4 筆花費/
  end

  test "All: every spending of yours, newest first, headed in your language, safe for a spreadsheet" do
    get household_spending_export_path(@home, format: :csv, pick: "all")
    assert_response :success
    assert_equal "text/csv", response.media_type
    assert_match(/filename="spending-2019-2026.csv"/, response.headers["Content-Disposition"])
    assert response.body.start_with?("\uFEFF"), "a BOM, so Excel reads 中文"
    rows = csv_rows
    assert_equal %w[日期 金額 幣別 類別 買了什麼 備註 付款方式], rows.first
    assert_equal 5, rows.size
    assert_equal [ "2026-12-16", "280", "TWD", "餐飲", "晚餐", nil, nil ], rows[1]
    assert_equal "'=SUM(A1)", rows[2][4], "a formula is shown, not run"
    assert_equal [ "2019-09-21", "180", "TWD", "餐飲", "牛肉麵", "和同事", "信用卡 ··1234" ], rows[3]
    assert_equal "120.5", rows[4][1]
    assert_no_match "Sam's", response.body
  end

  test "a year, or from… to…" do
    get household_spending_export_path(@home, format: :csv, pick: "2019")
    assert_match(/spending-2019.csv/, response.headers["Content-Disposition"])
    assert_equal %w[牛肉麵 早餐], csv_rows.drop(1).map { it[4] }

    # From and To either way round
    get household_spending_export_path(@home, format: :csv, pick: "range", from: "2025-03", to: "2019-09")
    assert_match(/spending-2019-09-2025-03.csv/, response.headers["Content-Disposition"])
    assert_equal [ "'=SUM(A1)", "牛肉麵" ], csv_rows.drop(1).map { it[4] }
  end

  test "Find › Download these: exactly what Find found" do
    get household_spendings_path(@home, find: 1, q: "牛肉")
    assert_select "a[data-spending-find-download]", text: /下載這 1 筆/
    href = css_select("a[data-spending-find-download]").first["href"]
    get href
    assert_match(/spending-find-2026-12-17.csv/, response.headers["Content-Disposition"])
    assert_equal [ "牛肉麵" ], csv_rows.drop(1).map { it[4] }

    get household_spending_export_path(@home, format: :csv, find: 1, in_year: 2019)
    assert_equal 2, csv_rows.size - 1
  end

  test "without JavaScript: the sheet's choices as a page" do
    get household_spending_export_path(@home)
    assert_response :success
    assert_select "form[action=?] input[name=pick][value=all][checked]", household_spending_export_path(@home, format: :csv)
  end
end
