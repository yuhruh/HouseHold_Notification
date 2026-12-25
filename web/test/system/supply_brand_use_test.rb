require "test_helper"

# The item page with several brands: no Used button at the top; each brand's line opens "How many did you
# use?" under it (supplies/brand_use), one at a time, and the ✓ line with Undo shows under that line
class SupplyBrandUseTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["BRAND_USE_SHOTS"]

  setup { page.current_window.resize_to(390, 844) }

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  def shampoo
    home = households(:home)
    home.supplies.create!(name: "Shampoo", unit: "bottle", level: 0, guess_days_per_unit: 30).tap do |item|
      [ [ "Pantene", 3, 9 ], [ "Dove", 2, 6 ], [ "Lux", 1, 3 ] ].each do |name, quantity, ago|
        Supplies::LogPurchase.call(item.reload, { quantity:, total_price: 300, purchased_on: home.today - ago, left_before: item.level, product_name: name }, user: users(:alex))
      end
    end
  end

  test "tap a brand, pick 2: saved for that brand, ✓ line under it, Undo takes it back; one line open at a time" do
    item = shampoo
    sign_in
    visit household_supply_path(households(:home), item)
    card = "#forecast_supply_#{item.id}"
    assert_selector card, text: "In stock by brand"
    assert_no_selector "#{card} summary", text: "Used 1 bottle"
    assert_selector card, text: "Tap a brand to record what you used."
    shot "1-page"

    find("summary[aria-label='Record what you used: Pantene']").click
    within("#{card} details[open][data-brand-use]") do
      assert_text "How many bottles did you use?"
      assert_text "Pantene · 3 left"
    end
    shot "2-open"
    find("summary[aria-label='Record what you used: Dove']").click
    assert_selector "#{card} details[open][data-brand-use]", count: 1
    assert_selector "#{card} details[open] summary[aria-label='Record what you used: Dove']"

    find("summary[aria-label='Record what you used: Pantene']").click
    within("#{card} details[open][data-brand-use]") { find("button[aria-label='Used 2: Pantene']").click }
    assert_selector "#{card} details[data-brand-use] ~ [data-controller=used-line]", text: "Pantene", wait: 5
    assert_no_selector "#{card} details[open]"
    assert_equal 1, item.reload.brands.find("Pantene").left
    shot "3-saved"

    within("#{card} [data-controller=used-line]") { click_on "Undo" }
    assert_selector "#{card} details[data-brand-use] ~ [data-controller=used-line]", text: "Undone", wait: 5
    assert_equal 3, item.reload.brands.find("Pantene").left
  end

  test "Other: any number up to what that brand has; using a brand up drops its line" do
    item = shampoo
    sign_in
    visit household_supply_path(households(:home), item)
    find("summary[aria-label='Record what you used: Dove']").click
    within("details[open][data-brand-use]") do
      find("input[name=other][aria-label='How many bottles']").set("2")
      click_on "Save"
    end
    # Dove's last two: Dove leaves the list, so the ✓ line shows under the buttons
    assert_selector "#forecast_supply_#{item.id} [data-controller=used-line]", text: "Dove", wait: 5
    assert_no_selector "summary[aria-label='Record what you used: Dove']"
    assert_equal 0, item.reload.brands.find("Dove")&.left.to_i
  end
end
