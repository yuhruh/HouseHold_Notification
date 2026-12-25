require "test_helper"

# Expires from a made date + shelf life: "Only a made date on it? Work it out" opens Made on + Lasts under
# Expires, which fills itself in (green) and is what's saved; typing in Expires yourself keeps your date
class SupplyExpiryCalcTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["EXPIRY_SHOTS"]

  setup { page.current_window.resize_to(390, 844) }

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  def set_date(field, iso)
    page.execute_script("arguments[0].value = arguments[1]; arguments[0].dispatchEvent(new Event('input', { bubbles: true }))", field, iso)
  end

  def calc_box = find("[data-expiry-calc-box]:not([hidden])")

  setup do
    @home = households(:home)
    @paper = @home.supplies.create!(name: "Laundry capsules", unit: "piece", level: 5, level_at: Time.current, guess_days_per_unit: 2).tap do
      Supplies::RecordCount.call(it, 5, user: users(:alex))
    end
  end

  test "Bought on a phone: made date + 3 years fills Expires and saves it; months land on the month's last day; your own date stays" do
    sign_in
    visit new_household_supply_purchase_path(@home, @paper)
    find("input[name='supply_purchase[quantity]']").set(31)
    find("input[name='supply_purchase[total_price]']").set(157)
    find("summary", text: "More: date, expiry").click
    expires = find("input[name='supply_purchase[expires_on]']")
    assert_no_selector "[data-expiry-calc-box]:not([hidden])"
    shot "1-bought-link"

    click_on "Only a made date on it? Work it out ›"
    assert_no_button "Only a made date on it? Work it out ›"
    set_date(calc_box.find("input[type=date]"), "2025-01-13")
    calc_box.fill_in "Lasts", with: "3"
    assert_equal "2028-01-13", expires.value
    assert_match(/bg-green-50/, expires[:class])
    assert_selector "[data-expiry-calc-target=result]", text: "✓ Made Jan 13, 2025 + 3 years = expires Jan 13, 2028"
    scroll_to calc_box, align: :center
    shot "2-bought-worked-out"

    # Months: Jan 31 + 1 month is Feb 28; days count on
    set_date(calc_box.find("input[type=date]"), "2025-01-31")
    calc_box.fill_in "Lasts", with: "1"
    calc_box.select "months"
    assert_equal "2025-02-28", expires.value
    assert_selector "[data-expiry-calc-target=result]", text: "+ 1 month = expires Feb 28, 2025"
    calc_box.select "days"
    calc_box.fill_in "Lasts", with: "30"
    assert_equal "2025-03-02", expires.value

    # Typing their own date: it stays, no longer green, the line goes
    set_date(expires, "2027-06-30")
    assert_no_match(/bg-green-50/, expires[:class])
    assert_no_selector "[data-expiry-calc-target=result]", text: "✓"
    # Changing Made on or Lasts again works it out again
    calc_box.select "years"
    calc_box.fill_in "Lasts", with: "2"
    assert_equal "2027-01-31", expires.value

    click_on "Save"
    assert_text "Saved", wait: 10
    assert_equal Date.new(2027, 1, 31), @paper.purchases.order(:id).last.expires_on
  end

  test "Correct a purchase on a computer: the same link under Expires; 中文" do
    page.current_window.resize_to(1280, 900)
    @paper.purchases.create!(household: @home, quantity: 31, purchased_on: @home.today, total_price: 157, store: "Store", left_before: 5, created_by: users(:alex))
    users(:alex).update!(locale: "zh-TW")
    sign_in
    visit edit_household_supply_path(@home, @paper)
    click_on "只有製造日期？幫你算 ›"
    set_date(calc_box.find("input[type=date]"), "2025-01-13")
    calc_box.fill_in "保存期限", with: "24"
    calc_box.select "個月"
    expires = find("input[name$='[expires_on]']:not([disabled])", match: :first)
    assert_equal "2027-01-13", expires.value
    assert_selector "[data-expiry-calc-target=result]", text: "✓ 製造 2025年1月13日 ＋ 24 個月 ＝ 2027年1月13日 到期"
    scroll_to calc_box, align: :center
    shot "3-correct-zh"
  end
end
