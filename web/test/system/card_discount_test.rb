require "test_helper"

# Record Payment › "+ Card discount or bonus?": a small receipt, Amount due − Card discount = You paid.
# Paid in full pays the rest; ✕ makes the discount 0 again; Partly paid shows what's left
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

  test "a card discount is optional: open it, type 100, pay 450; ✕ takes it off; Partly paid shows what's left" do
    sign_in
    visit edit_household_record_path(@home, @record, pay: 1)
    assert_no_selector "[data-paid-amount-target=receipt]" # closed until asked for
    find("[data-paid-amount-target=discountLink]").click
    find("#record_amount_discount").fill_in(with: "100")
    assert_selector "[data-paid-amount-target=receiptPaid]", text: "NT$450"
    assert_equal "450", find("#record_amount_paid", visible: :all).value

    find("[data-paid-amount-target=discountClose]").click
    assert_no_selector "[data-paid-amount-target=receipt]"
    assert_equal "550", find("#record_amount_paid", visible: :all).value
    assert_equal "", find("#record_amount_discount", visible: :all).value

    find("[data-paid-amount-target=discountLink]").click
    find("#record_amount_discount").fill_in(with: "100")
    find("#paid_choice_partial").click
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
end
