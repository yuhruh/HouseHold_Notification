require "test_helper"

# Spending on a phone: New › Spending, the amount checked as it's typed (a red line under How much and
# Save off for a negative or 0 amount), then the month: a tapped day opens its rows, a tapped kind
# shows only that kind on the calendar
class SpendingTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["SPENDING_SHOTS"]

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  setup do
    # Phone tests share one window, and some resize it to a computer's: start from a phone's
    page.current_window.resize_to(390, 844)
    @home = households(:home)
    @alex = users(:alex)
    SpendingKind.seed_for(@alex, @home)
    kinds = @home.spending_kinds.where(user: @alex).index_by(&:name_zh)
    @today = @home.today
    # Shaped like a real month: lunches and coffee most days, a haircut, transport, some shopping
    [ [ 0, 65, "餐飲", "咖啡" ], [ 1, 500, "剪髮", "剪頭髮" ], [ 1, 280, "餐飲", "晚餐" ], [ 1, 35, "交通", "捷運" ],
      [ 2, 110, "餐飲", "午餐" ], [ 2, 199, "購物", "襪子" ], [ 3, 95, "餐飲", "午餐" ] ].each do |ago, amount, kind, note|
      day = @today - ago
      next unless day.month == @today.month
      @home.spendings.create!(user: @alex, kind: kinds[kind], spent_on: day, amount:, note:)
    end
    @food = kinds["餐飲"]
  end

  test "phone and computer: picking a month and a year opens it straight away" do
    old = Date.new(@today.year - 3, 11, 6)
    @home.spendings.create!(user: @alex, kind: @food, spent_on: old, amount: 4_321, note: "舊的午餐")
    sign_in
    visit household_spendings_path(@home)
    # The month's name is the heading: tapping it opens the month and year picks
    assert_selector "[data-spending-month-picker] h2", text: @today.strftime("%B %Y")
    assert_no_selector "select#spending_pick_year"
    find("[data-spending-month-picker] summary").click
    shot "month-pick-phone"
    select old.year.to_s, from: "spending_pick_year"
    assert_selector "[data-spending-month]", text: Date.new(old.year, @today.month, 1).strftime("%B %Y"), visible: :all
    find("[data-spending-month-picker] summary").click unless page.has_selector?("select#spending_pick_month", wait: 1)
    select "Nov", from: "spending_pick_month"
    assert_selector "[data-spending-calendar] a[data-spending-day='#{old.iso8601}']", text: "4.3k"
    assert_current_path(/m=11&y=#{old.year}/)
    assert_no_selector "[data-spending-filter]"
    shot "month-pick-phone-picked"

    page.current_window.resize_to(1280, 900)
    visit household_spendings_path(@home)
    find("[data-spending-month-picker] summary").click
    assert_selector "select#spending_pick_month"
    shot "month-pick-computer"
  end

  test "phone and computer: Find opens on its own; words alone find every year as you type; a filter narrows" do
    old = Date.new(@today.year - 3, 11, 6)
    @home.spendings.create!(user: @alex, kind: @food, spent_on: old, amount: 180, note: "牛肉麵")
    @home.spendings.create!(user: @alex, kind: @food, spent_on: old.prev_year, amount: 150, note: "紅燒牛肉麵", memo: "和同事")
    sign_in
    visit household_spendings_path(@home)
    assert_no_selector "[data-spending-find]"
    # "Search your spending…" opens Find with the cursor already in its box
    click_on "Search your spending…"
    assert_selector "[data-spending-find] input[name=q]"
    assert_equal "spending_find_q", page.evaluate_script("document.activeElement.id")
    assert_no_selector "[data-spending-calendar]"
    fill_in "spending_find_q", with: "牛肉"
    assert_selector "[data-spending-find-total]", text: /2 found/
    assert_selector "[data-spending-find-list] li", count: 2
    assert_selector "[data-spending-find-list] li:first-child", text: "牛肉麵"
    assert_equal "牛肉", find("#spending_find_q").value, "the box keeps what was typed"
    shot "find-phone"
    find("[data-spending-find-filters] summary").click
    find("label", text: (old.year - 1).to_s).click
    assert_selector "[data-spending-find-total]", text: /1 found/
    shot "find-phone-filtered"
    find("a[data-spending-find-close]").click
    assert_selector "[data-spending-calendar]"

    page.current_window.resize_to(1280, 900)
    visit household_spendings_path(@home, find: 1, q: "牛肉")
    assert_selector "[data-spending-find-side]", text: /by kind/i
    shot "find-computer"
  end

  test "phone and computer: Export opens its sheet; the line follows the pick; Download closes it with a ✓ line" do
    @home.spendings.create!(user: @alex, kind: @food, spent_on: Date.new(@today.year - 2, 5, 3), amount: 90, note: "舊的")
    sign_in
    visit household_spendings_path(@home)
    total = @home.spendings.of(@alex).count
    find("a[data-spending-export-button]").click
    assert_selector "dialog[data-spending-export-sheet][open]"
    assert_selector "[data-spending-export-target=line]", text: "#{total} spendings · All · CSV"
    assert_no_selector "#spending_export_from"
    find("label", text: (@today.year - 2).to_s).click
    assert_selector "[data-spending-export-target=line]", text: "1 spending · #{@today.year - 2}"
    find("label", text: "From… to…").click
    assert_selector "#spending_export_from"
    shot "export-phone"
    find("[data-spending-export-download]").click
    assert_no_selector "dialog[data-spending-export-sheet][open]"
    assert_selector "[data-spending-export-target=done]", text: /Downloaded #{total} spendings/

    page.current_window.resize_to(1280, 900)
    visit household_spendings_path(@home)
    shot "export-computer-row"
    page.current_window.resize_to(1100, 900)
    shot "export-narrow-computer-row"
    find("a[data-spending-export-button]").click
    assert_selector "dialog[data-spending-export-sheet][open]"
    shot "export-computer"
  end

  test "phone: a negative or 0 amount shows a red line under How much and turns Save off" do
    sign_in
    visit new_household_spending_path(@home, locale: "en")
    amount = find("#spending_amount")
    save = find("button[data-spending-form-target=submit]")

    # A new form: no red line yet, Save waits for an amount
    assert save.disabled?
    assert_selector "#spending_amount_error", visible: :hidden

    amount.fill_in(with: "-50")
    assert_selector "#spending_amount_error", visible: true, text: "Amount can't be less than 0"
    assert_equal "true", amount["aria-invalid"]
    assert_includes amount[:class], "border-red-600"
    assert save.disabled?
    shot "1-negative"

    amount.fill_in(with: "120")
    assert_selector "#spending_amount_error", visible: :hidden
    assert_equal "false", amount["aria-invalid"]
    assert_not save.disabled?

    amount.fill_in(with: "0")
    assert_selector "#spending_amount_error", visible: true, text: "Type an amount more than 0"
    assert save.disabled?

    amount.fill_in(with: "")
    assert_selector "#spending_amount_error", visible: true, text: "Type an amount more than 0"
    assert save.disabled?

    amount.fill_in(with: "1000000")
    assert_selector "#spending_amount_error", visible: true, text: "Amount is too large"
    assert save.disabled?
  end

  test "phone: a Note past 500 characters shows a red line under it and turns Save off" do
    sign_in
    visit new_household_spending_path(@home, locale: "en")
    find("#spending_amount").fill_in(with: "1280")
    memo = find("#spending_memo")
    save = find("button[data-spending-form-target=submit]")
    assert_selector "#spending_memo_count", text: "0 / 500"
    assert_selector "#spending_memo_error", visible: :hidden

    memo.fill_in(with: "a" * 501)
    assert_selector "#spending_memo_error", visible: true, text: "Note can be up to 500 characters"
    assert_selector "#spending_memo_count", text: "501 / 500"
    assert_equal "true", memo["aria-invalid"]
    assert save.disabled?
    shot "5-note-too-long"

    memo.fill_in(with: "Birthday dinner with Amy")
    assert_selector "#spending_memo_error", visible: :hidden
    assert_selector "#spending_memo_count", text: "24 / 500"
    assert_not save.disabled?
    shot "6-note"
    save.click
    assert_selector "[data-spending-memo]", text: "Birthday dinner with Amy"
  end

  test "phone: New › Spending, 120 for Food; then a day and a kind" do
    sign_in
    visit household_spendings_path(@home, locale: "en")
    before = @home.spendings.where(spent_on: @today).sum(:amount)
    shot "2-month"

    find("nav#tab-bar button[aria-haspopup=dialog]").click
    find("dialog[open] a[data-new-card=spending]").click
    find("#spending_amount").fill_in(with: "120")
    find("#spending_note").fill_in(with: "午餐 便當")
    find("label", text: "Food").click
    find("button[data-spending-form-target=submit]").click

    assert_selector "#notice", text: "Saved 午餐 便當 · NT$120"
    today_cell = find("a[data-spending-day='#{@today.iso8601}']")
    assert_includes today_cell.text, (before + 120).round.to_s
    assert_equal before + 120, @home.spendings.where(spent_on: @today).sum(:amount)
    # Back on the month, the day just added to opens with the new row in it
    assert_selector "section[data-spending-day='#{@today.iso8601}'].fixed", text: "午餐 便當"
    shot "2b-saved"
    find("section[data-spending-day] a[aria-label='Close']").click
    assert_no_selector "section[data-spending-day].fixed"

    # A tapped day opens as a sheet with its rows and Add to that day
    yesterday = @today - 1
    if yesterday.month == @today.month
      find("a[data-spending-day='#{yesterday.iso8601}']").click
      assert_selector "section[data-spending-day='#{yesterday.iso8601}']", text: "剪頭髮"
      assert_selector "a[data-spending-add-to='#{yesterday.iso8601}']"
      shot "3-day"
      find("section[data-spending-day] a[aria-label='Close']").click
      assert_no_selector "section[data-spending-day].fixed"
    end

    # A tapped kind: the calendar shows only it, with a ✕ chip to see all again
    find("a[data-spending-kind='#{@food.id}']").click
    assert_selector "[data-spending-filter]", text: "Food"
    assert_selector "a[data-spending-kind='#{@food.id}'][aria-pressed=true]"
    # The key under the calendar: the picked kind's line in use, the month's greyed
    assert_selector "[data-spending-big-key-kind]", text: "Big day for Food"
    assert_selector "[data-spending-big-key-month].text-gray-400"
    page.scroll_to(find("[data-spending-big-key]"), align: :center)
    shot "4-kind"
    find("[data-spending-filter] a").click
    assert_no_selector "[data-spending-filter]"
    assert_selector "[data-spending-big-key-kind].text-gray-400", text: "Big day for the kind picked"
    page.current_window.resize_to(1280, 900)
    page.scroll_to(find("[data-spending-big-key]"), align: :center)
    shot "4b-key-computer"
    find("a[data-spending-kind='#{@food.id}']").click
    assert_selector "[data-spending-big-key-kind]", text: "Big day for Food"
    page.scroll_to(find("[data-spending-big-key]"), align: :center)
    shot "4c-key-computer-kind"
  end

  test "phone: Paid with › + Add New… opens the new-method box; Save adds it to Payment Methods" do
    @home.payment_methods.create!(name: "街口支付", kind: "e_wallet", user: users(:alex))
    sign_in
    visit new_household_spending_path(@home, locale: "en")
    assert_selector "[data-new-payment-method-target=fields]", visible: :hidden
    find("#spending_amount").fill_in(with: "120")
    find("#spending_payment_method_id").select("+ Add New…")
    assert_selector "[data-new-payment-method-target=fields]", visible: true, text: "New payment method"
    assert_equal "new_payment_method_name", page.evaluate_script("document.activeElement.id")

    find("#new_payment_method_name").fill_in(with: "街口支付")
    assert_selector "[data-new-payment-method-target=same]", visible: true, text: "You already have 街口支付"
    find("#new_payment_method_name").fill_in(with: "Cube card")
    assert_selector "[data-new-payment-method-target=same]", visible: :hidden
    find("#new_payment_method_kind").select("Card")
    find("#new_payment_method_last4").fill_in(with: "5678")
    shot "paid-with-new"
    find("button[data-spending-form-target=submit]").click

    assert_text "Cube card ··5678 was added to Payment Methods."
    assert_equal "Cube card", @home.spendings.order(:id).last.payment_method.name
  end
end
