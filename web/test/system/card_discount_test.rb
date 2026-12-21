require "test_helper"

# Record Payment's receipt, always there: Amount due − Card discount = You paid. Paid in full pays the rest;
# emptying the discount makes it 0 again; Partly paid types into You paid and shows what's left. The whole
# form, Save included, fits a 390×664 phone screen (iPhone 15 in Safari) above the tab bar
class CardDiscountTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 900 ]

  setup do
    @home = households(:home)
    Categories::Seed.call(@home)
    water = @home.categories.find_by!(record_type: "expense", name_zh: "水費")
    @record = @home.records.create!(record_type: "expense", category: water, period: Period.parse(2026, "10月-11月"), amount_required: 550)
  end

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  test "a card discount is optional: always there, type 100, pay 450; empty it for 0; Partly paid types into You paid" do
    sign_in
    visit edit_household_record_path(@home, @record, pay: 1)
    assert_selector "#record_amount_discount" # always there, no link to open it
    assert_selector "[data-paid-amount-target=receiptPaid]", text: "NT$550"
    assert_no_selector "#record_amount_paid" # Paid in full: the total, not a box
    assert_no_selector "[data-paid-amount-target=kindRow]" # no discount, no kind
    find("#record_amount_discount").fill_in(with: "100")
    assert_selector "[data-paid-amount-target=receiptPaid]", text: "NT$450"
    assert_selector "[data-paid-amount-target=kindRow]"
    assert_equal "450", find("#record_amount_paid", visible: :all).value

    find("#record_amount_discount").set("", clear: :backspace)
    assert_selector "[data-paid-amount-target=receiptPaid]", text: "NT$550"
    assert_no_selector "[data-paid-amount-target=kindRow]"
    assert_equal "550", find("#record_amount_paid", visible: :all).value

    find("#record_amount_discount").fill_in(with: "100")
    find("#paid_choice_partial").click
    assert_no_selector "[data-paid-amount-target=receiptPaid]"
    find("#record_amount_paid").fill_in(with: "200")
    assert_selector "[data-paid-amount-target=receiptLeftAmount]", text: "NT$250"
    find("#record_amount_paid").fill_in(with: "500")
    assert_selector "#amount_paid_warning", visible: true
    assert find("button[type=submit]", match: :first).disabled?

    find("#paid_choice_full").click
    assert_equal "450", find("#record_amount_paid", visible: :all).value
    find("button[type=submit]", match: :first).click
    assert_no_selector "#record_amount_discount", wait: 10
    @record.reload
    assert @record.settled
    assert_equal [ BigDecimal("450"), BigDecimal("100") ], [ @record.amount_paid, @record.amount_discount ]
  end

  test "a card discount below 0, over the amount due or with cents TWD doesn't have is marked red and Save waits" do
    sign_in
    visit edit_household_record_path(@home, @record, pay: 1)
    save = find("button[type=submit]", match: :first)
    assert_no_selector "#amount_discount_warning"

    find("#record_amount_discount").fill_in(with: "-100")
    assert_selector "#amount_discount_warning", text: "between 0 and the amount due"
    assert save.disabled?
    assert_selector "[data-paid-amount-target=receiptPaid]", text: "NT$550" # read as 0, never NT$650

    find("#record_amount_discount").fill_in(with: "600")
    assert_selector "#amount_discount_warning"
    assert save.disabled?

    # TWD has no cents
    find("#record_amount_discount").fill_in(with: "100.5")
    assert_selector "#amount_discount_warning", text: "TWD amounts are whole numbers"
    assert save.disabled?

    find("#record_amount_discount").fill_in(with: "100")
    assert_no_selector "#amount_discount_warning"
    assert_not save.disabled?
  end

  test "Partly paid: You paid below 0 or with cents TWD doesn't have is marked red, with nothing left to pay beside it" do
    sign_in
    visit edit_household_record_path(@home, @record, pay: 1)
    save = find("button[type=submit]", match: :first)
    find("#paid_choice_partial").click

    find("#record_amount_paid").fill_in(with: "-50")
    assert_selector "#amount_paid_warning", text: "between 0 and the amount due"
    assert_no_selector "[data-paid-amount-target=receiptLeft]" # not "NT$600 left to pay"
    assert save.disabled?

    find("#record_amount_paid").fill_in(with: "200.5")
    assert_selector "#amount_paid_warning", text: "TWD amounts are whole numbers"
    assert_no_selector "[data-paid-amount-target=receiptLeft]"
    assert save.disabled?

    find("#record_amount_paid").fill_in(with: "200")
    assert_no_selector "#amount_paid_warning"
    assert_selector "[data-paid-amount-target=receiptLeftAmount]", text: "NT$350"
    assert_not save.disabled?
  end

  test "USD takes cents but not a third decimal" do
    @record.update!(currency: "USD", amount_required: 15.49)
    sign_in
    visit edit_household_record_path(@home, @record, pay: 1)
    save = find("button[type=submit]", match: :first)

    find("#record_amount_discount").fill_in(with: "2.50")
    assert_selector "[data-paid-amount-target=receiptPaid]", text: "12.99"
    assert_no_selector "#amount_discount_warning"
    assert_not save.disabled?

    find("#record_amount_discount").fill_in(with: "2.505")
    assert_selector "#amount_discount_warning", text: "USD amounts go to 2 decimal places"
    assert save.disabled?
  end

  test "what kind: filled in from the payment method's last one; Change shows chips; + Other… types a new one" do
    water = @record.category
    pay = @home.payment_methods.create!(name: "LINE Pay", kind: "other", user: users(:alex))
    card = @home.payment_methods.create!(name: "Card", kind: "card", user: users(:alex))
    @home.records.create!(record_type: "expense", category: water, period: Period.parse(2026, "6月-7月"), amount_required: 500, amount_paid: 400,
      amount_discount: 100, discount_kind: "LINE Points", paid_on: Date.new(2026, 8, 5), payment_method: pay)
    @home.records.create!(record_type: "expense", category: water, period: Period.parse(2026, "8月-9月"), amount_required: 500, amount_paid: 450,
      amount_discount: 50, discount_kind: "Pi 幣", paid_on: Date.new(2026, 7, 5), payment_method: card)
    sign_in
    visit edit_household_record_path(@home, @record, pay: 1) # LINE Pay: the last payment method for 水費
    find("#record_amount_discount").fill_in(with: "100")
    assert_selector "[data-discount-kind-target=filled]", text: /LINE Points/
    assert_selector "[data-discount-kind-target=filledWhy]", text: "· like last time"
    assert_equal "LINE Points", find("#record_discount_kind", visible: :all).value

    find("#record_payment_method_id").select("Card")
    assert_selector "[data-discount-kind-target=filled]", text: /Pi 幣/
    find("[data-action='discount-kind#change']").click
    assert_selector "button[data-discount-kind-target=chip][aria-pressed=true]", text: "Pi 幣"
    find("button[data-discount-kind-target=chip]", text: "Pi 幣").click
    assert_equal "", find("#record_discount_kind", visible: :all).value, "the picked one again: no kind"
    find("button[data-discount-kind-target=chip]", text: "LINE Points").click
    assert_equal "LINE Points", find("#record_discount_kind", visible: :all).value
    find("#record_payment_method_id").select("LINE Pay")
    assert_equal "LINE Points", find("#record_discount_kind", visible: :all).value, "picked by hand: a new payment method leaves it"

    find("[data-action='discount-kind#other']").click
    find("#record_discount_kind").fill_in(with: "街口幣")
    find("button[data-action='discount-kind#ok']").click
    assert_selector "[data-discount-kind-target=filled]", text: /街口幣/
    find("button[type=submit]", match: :first).click
    assert_no_selector "#record_amount_discount", wait: 10
    assert_equal [ BigDecimal("100"), "街口幣" ], @record.reload.values_at(:amount_discount, :discount_kind)
  end

  # Bottom of Save (and of the card) is above the tab bar; Save at the left edge, Cancel at the right
  def assert_fits(state)
    box = ->(css) { page.evaluate_script("(() => { const r = document.querySelector(#{css.to_json}).getBoundingClientRect(); return [r.left, r.right, r.bottom] })()") }
    assert_equal [ 390, 664 ], page.evaluate_script("[window.innerWidth, window.innerHeight]")
    tab_top = page.evaluate_script("document.getElementById('tab-bar').getBoundingClientRect().top")
    save = box.("form > div.justify-between button[type=submit]")
    cancel = box.("form > div.justify-between > a")
    card = box.("section[aria-labelledby=payment_heading]")
    assert_operator save[2], :<=, tab_top, "#{state}: Save Payment's bottom (#{save[2].round}) is under the tab bar (#{tab_top.round})"
    assert_in_delta card[0], save[0], 6, "#{state}: Save at the left edge"
    assert_in_delta card[1], cancel[1], 6, "#{state}: Cancel at the right edge"
    page.save_screenshot(Rails.root.join("tmp/screenshots/fit_#{state.parameterize}.png").to_s) if ENV["FIT_SHOTS"]
    puts "#{state}: Save bottom #{save[2].round}px, tab bar top #{tab_top.round}px, #{(tab_top - save[2]).round}px to spare"
  end

  test "Record Payment fits a 390×664 phone screen: no discount, a discount with its kind, Change, Partly paid; Edit Payment too" do
    pay = @home.payment_methods.create!(name: "LINE Pay", kind: "other", user: users(:alex))
    @home.records.create!(record_type: "expense", category: @record.category, period: Period.parse(2026, "6月-7月"), amount_required: 500, amount_paid: 400,
      amount_discount: 100, discount_kind: "LINE Points", paid_on: Date.new(2026, 8, 5), payment_method: pay)
    @home.records.create!(record_type: "expense", category: @record.category, period: Period.parse(2026, "4月-5月"), amount_required: 500, amount_paid: 450,
      amount_discount: 50, discount_kind: "Pi 幣", paid_on: Date.new(2026, 6, 5), payment_method: pay)
    @record.update!(due_on: Date.new(2026, 12, 21))
    sign_in
    # The page's own viewport, as Safari on an iPhone 15 shows it (a window can't be made this small)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 664, deviceScaleFactor: 2, mobile: true)
    visit edit_household_record_path(@home, @record, pay: 1)
    assert_selector "#record_amount_discount"
    assert_equal 0, page.evaluate_script("window.scrollY")
    assert_fits("no discount")

    find("#record_amount_discount").fill_in(with: "100")
    assert_selector "[data-discount-kind-target=filled]", text: /LINE Points/
    assert_fits("100 off, kind filled in")

    find("[data-action='discount-kind#change']").click
    assert_selector "button[data-discount-kind-target=chip]", text: "Pi 幣"
    assert_fits("Change: the chips")

    find("#record_amount_discount").set("", clear: :backspace)
    find("#paid_choice_partial").click
    find("#record_amount_paid").fill_in(with: "300")
    assert_selector "[data-paid-amount-target=receiptLeftAmount]", text: "NT$250"
    page.execute_script("window.scrollTo(0, 0)")
    assert_fits("Partly paid 300")

    find("button[type=submit]", match: :first).click
    assert_no_selector "#record_amount_discount", wait: 10
    visit edit_household_record_path(@home, @record, payment: 1)
    assert_selector "#record_amount_paid"
    assert_fits("Edit Payment, partly paid")
  end
end
