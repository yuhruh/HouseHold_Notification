require "test_helper"

# Supplies › an item › Plan a purchase on a phone: open the row, type the date on the pack, see
# what would be left, Buy 12 anyway or Buy 10 instead, then Restock filled in from the plan
class SupplyPlanTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["SUPPLY_PLAN_SHOTS"]

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  def supply_count(count) = count == 1 ? "1 bottle" : "#{count} bottles"

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  test "phone: 12 would leave ~2, Buy 12 anyway or Buy 10 instead, then Restock 10 filled in" do
    home = households(:home)
    today = home.today
    expires = today + 12
    milk = home.supplies.create!(name: "Soy milk", unit: "bottle", level: 2, level_at: Time.current, guess_days_per_unit: 1)
    Supplies::RecordCount.call(milk, 2, user: users(:alex))
    # What the page will work out (part of today's bottle may already count as used)
    plan = Supplies::PlanPurchase.new(milk.reload, forecast: milk.forecast, quantity: 12, expires_on: expires)
    left, instead = plan.left, plan.instead
    assert_equal :left, plan.state
    sign_in

    visit household_supply_path(home, milk)
    shot "1-row"
    find("a[data-plan-row]").click
    assert_selector "section[data-plan-card]", wait: 5
    assert_current_path household_supply_path(home, milk) # it opens in place
    within("section[data-plan-card]") do
      assert_selector "[data-plan-state=waiting]", text: "When do they expire?"
      find("#plan_quantity").set("12")
      find("#plan_expires_on").set(expires)
      assert_selector "[data-plan-state=left] [data-plan-answer]", text: "~#{left} of 12 bottles will expire before you use them", wait: 5
      assert_no_selector "a[data-plan-restock]"
      shot "2-left"

      click_on "Buy 12 anyway"
      assert_selector "[data-plan-state=kept]", text: "Buying 12: ~#{supply_count(left)} may expire", wait: 5
      assert_selector "a[data-plan-restock]", text: "Bought them? Restock 12 ›"
      shot "3-anyway"

      find("button[aria-label='One more']").click
      find("button[aria-label='One fewer']").click
      assert_selector "[data-plan-state=left]", wait: 5
      click_on "Buy #{instead} instead"
      assert_selector "[data-plan-state=fits]", text: "✓ You’ll use all #{instead} bottles before they expire", wait: 5
      assert_equal instead.to_s, find("#plan_quantity").value, "the field shows the number the answer is for"
      shot "4-instead"
      find("a[data-plan-restock]", text: "Bought them? Restock #{instead} ›").click
    end

    assert_selector "[data-plan-note]", text: "From your plan: ✓ all #{instead} bottles will be used before they expire.", wait: 5
    assert_equal instead.to_s, find("input[name='supply_purchase[quantity]']").value
    assert_equal expires.iso8601, find("input[name='supply_purchase[expires_on]']").value
    shot "5-restock"
    find("input[name='supply_purchase[total_price]']").set("390")
    find("form button[type=submit]", text: "Save").click

    assert_selector "h2", text: "Stock Forecast", wait: 5
    assert_equal 2 + instead, milk.reload.level
    assert_equal expires, milk.purchases.sole.expires_on
    assert_selector "a[data-plan-row]", text: "Plan a purchase"
    shot "6-saved"
  end
end
