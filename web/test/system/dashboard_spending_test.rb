require "test_helper"

# Expense Analysis on a phone: Bills, My spending or Both above the year. Both shows bills + my spending
# (Spent In) with a blue/purple bar, My spending only mine; the choice is remembered for the next visit,
# and the purple part opens the spending by kind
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

  test "phone: Bills, My spending or Both; the choice stays, and the purple part shows my spending by kind" do
    sign_in
    visit household_dashboard_path(@home, locale: "en")
    page.execute_script("localStorage.removeItem('dashboard-spending')")
    visit household_dashboard_path(@home, locale: "en")

    assert_selector "a[data-view=bills][aria-checked=true]", text: "Bills"
    assert_selector "[data-analysis-year=bills]", text: "Paid In #{@year}"
    assert_selector "[data-year-total]", text: money(@bills)
    assert_no_selector "[data-year-spending]"
    shot("1-bills")

    find("a[data-view=both]").click
    assert_selector "a[data-view=both][aria-checked=true]"
    assert_selector "[data-analysis-year=both]", text: "Spent In #{@year}"
    assert_selector "[data-year-total]", text: money(@bills + @mine)
    assert_selector "[data-analysis-year]", text: "My spending #{money(@mine)}"
    assert_selector "[data-year-spending].bg-violet-600"
    assert_no_selector "[data-my-spending]", visible: true # a sheet only when the purple part is tapped
    shot("2-both")

    # Remembered: an address without ?spending= comes back with Both
    visit household_dashboard_path(@home, locale: "en")
    assert_selector "a[data-view=both][aria-checked=true]", wait: 5
    assert_selector "[data-year-total]", text: money(@bills + @mine)

    find("[data-year-spending]").click
    sheet = find("section[data-my-spending]", visible: true)
    assert_match "My spending in #{@year} · #{money(@mine)}", sheet.text
    assert_match "Food", sheet.text
    shot("3-kinds")
    sheet.click_on "Open the Spending tab"
    assert_selector "[data-spending-month]"

    # My spending: only mine, no bill charts; remembered too
    visit household_dashboard_path(@home, locale: "en")
    find("a[data-view=mine]").click
    assert_selector "[data-analysis-year=mine]", text: "My spending in #{@year}"
    assert_selector "[data-year-total]", text: money(@mine)
    assert_selector "h2", text: "My Spending Each Month"
    assert_no_selector "h2", text: "Water, Electricity And Gas"
    assert_no_selector "[data-analysis-tile]" # To Pay, Overdue, Coming Up are bills
    shot("4-mine")
    visit household_dashboard_path(@home, locale: "en")
    assert_selector "a[data-view=mine][aria-checked=true]", wait: 5

    find("a[data-view=bills]").click
    assert_selector "[data-year-total]", text: money(@bills)
    visit household_dashboard_path(@home, locale: "en")
    assert_selector "a[data-view=bills][aria-checked=true]"
  end

  test "computer: with Both, the kinds sit beside the year card" do
    page.current_window.resize_to(1440, 1000)
    sign_in
    visit household_dashboard_path(@home, locale: "en", spending: "both")
    assert_selector "section[data-my-spending]", visible: true, text: "My spending in #{@year}"
    assert_selector "[data-year-total]", text: money(@bills + @mine)
    shot("5-computer")
  end

  test "computer: Count sits by Count Spending; the year and Bills to handle, one height, half each; My spending hides it" do
    page.current_window.resize_to(1440, 1000)
    sign_in
    visit household_dashboard_path(@home, locale: "en", spending: "bills")
    assert_selector "a[data-view=bills][aria-checked=true]"
    card = find("#analysis_year")
    row = card.find(:xpath, "..")
    assert_operator card.evaluate_script("this.getBoundingClientRect().width"), :<, row.evaluate_script("this.getBoundingClientRect().width") / 2,
      "the year bar is no longer as wide as the page"
    assert_selector "[data-analysis-tile]", count: 3
    box = ->(el) { el.evaluate_script("(r => [r.top, r.height, r.width])(this.getBoundingClientRect())") }
    handle = find("section[data-bills-to-handle]", text: "Bills to handle")
    (card_top, card_h, card_w), (h_top, h_h, h_w) = box.(card), box.(handle)
    assert_in_delta card_top, h_top, 1, "Bills to handle sits beside the year card"
    assert_in_delta card_h, h_h, 1, "the same height"
    assert_in_delta card_w, h_w, 2, "each half the row"
    shot("6-computer-bills")

    find("a[data-view=mine]").click
    assert_selector "[data-analysis-year=mine]"
    assert_no_selector "[data-bills-to-handle]"
    assert_no_selector "[data-analysis-tile]"
    assert_selector "section[data-my-spending]", visible: true, text: "Food"
    assert_in_delta box.(find("#analysis_year"))[1], box.(find("section[data-my-spending]"))[1], 1, "the kinds card is as tall as the year card"
    shot("7-computer-mine")
  end
end
