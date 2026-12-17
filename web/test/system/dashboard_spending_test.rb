require "test_helper"

# Expense Analysis on a phone with Add my spending: the switch turns the year card from bills (Paid In)
# into bills + my spending (Spent In) with a blue/green bar, is remembered for the next visit, and the
# green part opens the spending by kind
class DashboardSpendingTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["ANALYSIS_SHOTS"]

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  setup do
    page.current_window.resize_to(390, 844)
    @home = households(:home)
    @alex = users(:alex)
    Categories::Seed.call(@home)
    @today = @home.today
    @year = @today.year
    # Shaped like a real year so far: water every two months, power monthly, the building fee once
    water = @home.categories.find_by!(name_zh: "水費")
    power = @home.categories.find_by!(name_zh: "電費")
    fee = @home.categories.find_by!(name_zh: "社區管理費")
    bill = ->(category, months, amount, paid_on) do
      @home.records.create!(record_type: "expense", category:, period: Period.parse(@year, months), amount_required: amount, amount_paid: amount, paid_on:)
    end
    bill.(fee, "全年", 36_000, Date.new(@year, 1, 20))
    (1...@today.month).each do |m|
      bill.(power, "#{m}月", 900 + m * 40, Date.new(@year, m, 25))
      bill.(water, "#{m - 1}月-#{m}月", 580, Date.new(@year, m, 15)) if m.even?
    end
    SpendingKind.seed_for(@alex, @home)
    kinds = @home.spending_kinds.where(user: @alex).index_by(&:name_zh)
    (1..@today.month).each do |m|
      @home.spendings.create!(user: @alex, kind: kinds["餐飲"], spent_on: Date.new(@year, m, 1), amount: 3_200 + m * 50, note: "午餐")
      @home.spendings.create!(user: @alex, kind: kinds["交通"], spent_on: Date.new(@year, m, 2), amount: 800)
    end
    @home.spendings.create!(user: @alex, kind: kinds["剪髮"], spent_on: Date.new(@year, 1, 3), amount: 500)
    @mine = @home.spendings.where(user: @alex).sum(:amount)
    @bills = @home.records.where(paid_on: Date.new(@year, 1, 1)..).sum(:amount_paid)
  end

  def money(amount) = "NT$#{ActiveSupport::NumberHelper.number_to_delimited(amount.to_i)}"

  test "phone: Add my spending adds the year's spending, stays on, and the green part shows it by kind" do
    sign_in
    visit household_dashboard_path(@home, locale: "en")
    page.execute_script("localStorage.removeItem('dashboard-spending')")
    visit household_dashboard_path(@home, locale: "en")

    switch = find("a[data-add-spending][role=switch]")
    assert_equal "false", switch["aria-checked"]
    assert_selector "[data-analysis-year]", text: "Paid In #{@year}"
    assert_selector "[data-year-total]", text: money(@bills)
    assert_no_selector "[data-year-spending]"
    shot("1-off")

    switch.click
    assert_selector "a[data-add-spending][aria-checked=true]"
    assert_selector "[data-analysis-year]", text: "Spent In #{@year}"
    assert_selector "[data-year-total]", text: money(@bills + @mine)
    assert_selector "[data-analysis-year]", text: "My spending #{money(@mine)}"
    assert_selector "[data-year-spending]"
    assert_no_selector "[data-my-spending]", visible: true # a sheet only when the green part is tapped
    shot("2-on")

    # Remembered: an address without ?spending= comes back with it on
    visit household_dashboard_path(@home, locale: "en")
    assert_selector "a[data-add-spending][aria-checked=true]", wait: 5
    assert_selector "[data-year-total]", text: money(@bills + @mine)

    find("[data-year-spending]").click
    sheet = find("section[data-my-spending]", visible: true)
    assert_match "My spending in #{@year} · #{money(@mine)}", sheet.text
    assert_match "Food", sheet.text
    shot("3-kinds")

    sheet.click_on "Open the Spending tab"
    assert_selector "[data-spending-month]"
    assert_current_path(/spending/)

    # Off again: bills only, and remembered too
    visit household_dashboard_path(@home, locale: "en")
    find("a[data-add-spending][aria-checked=true]").click
    assert_selector "a[data-add-spending][aria-checked=false]"
    assert_selector "[data-year-total]", text: money(@bills)
    visit household_dashboard_path(@home, locale: "en")
    assert_selector "a[data-add-spending][aria-checked=false]"
  end

  test "computer: with Add my spending on, the kinds sit beside the year card" do
    page.current_window.resize_to(1440, 1000)
    sign_in
    visit household_dashboard_path(@home, locale: "en", spending: "1")
    assert_selector "section[data-my-spending]", visible: true, text: "My spending in #{@year}"
    assert_selector "[data-year-total]", text: money(@bills + @mine)
    shot("4-computer")
  end
end
