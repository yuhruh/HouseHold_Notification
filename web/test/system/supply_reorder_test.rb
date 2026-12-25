require "test_helper"

# After Used 1 or Undo, Supplies' lists put themselves in order without a page refresh (supplies-order),
# once the ✓ line under the item's buttons has gone
class SupplyReorderTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 900 ]

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  # An item with its starting count, as New item saves it (Undo goes back to the count before)
  def supply(name, unit, level, days_per_unit)
    households(:home).supplies.create!(name:, unit:, level:, level_at: Time.current, guess_days_per_unit: days_per_unit).tap do
      Supplies::RecordCount.call(it, level, user: users(:alex))
    end
  end

  # Dish soap runs out in ~20 days and Toilet paper in ~24, both OK. One pack fewer and Toilet paper
  # runs out in ~12 days: Restock soon, so it belongs above Dish soap and on To Buy. The row holds still
  # while its ✓ line shows (8 seconds), then moves
  test "All: Used 1 asks, shows a ✓ line on the row, then moves the row; Undo on the line takes it back" do
    home = households(:home)
    soap = supply("Dish soap", "bottle", 1, 20)
    paper = supply("Toilet paper", "pack", 2, 12)
    to_buy_count = "nav.tab-row a[href$='tab=to_buy'] span.rounded-full"
    row = "#row_supply_#{paper.id}"
    sign_in

    visit household_supplies_path(home, tab: "all")
    assert_selector "#row_supply_#{soap.id} ~ #{row}"

    find("button[aria-label='Used 1 pack: Toilet paper']").click
    within(row) do
      assert_selector "[data-used-ask-question]", text: "Used 1 pack? 2 → 1 left"
      assert_no_selector "a[data-hide-while-asking]", text: "Details"
      find("button[aria-label=Cancel]").click
      assert_selector "a", text: "Details"
    end
    assert_equal 2, paper.reload.level, "Cancel saves nothing"

    find("button[aria-label='Used 1 pack: Toilet paper']").click
    within(row) { click_on "✓ Save" }
    assert_selector "#{row} [role=status]", text: "Used 1 · 2 → 1 pack left", wait: 5
    assert_selector "#{row}[data-used-flash] [data-used-was]", text: "2 →", visible: true
    assert_no_selector "#supply_toast *"
    assert_selector "#row_supply_#{soap.id} ~ #{row}" # it holds still while the line shows
    within("#{row} [role=status]") { click_on "Undo" }
    assert_selector "#{row} [role=status]", text: "Undone · 2 packs left", wait: 5
    assert_no_selector "#{row} [role=status] button"
    assert_no_selector "#{row} [role=status]", wait: 10
    assert_selector "#row_supply_#{soap.id} ~ #{row}"
    assert_no_selector to_buy_count
    assert_equal 2, paper.reload.level

    find("button[aria-label='Used 1 pack: Toilet paper']").click
    within(row) { click_on "✓ Save" }
    assert_selector "#{row} [role=status]", text: "Used 1 · 2 → 1 pack left", wait: 5
    assert_selector "#{row} ~ #row_supply_#{soap.id}", wait: 10
    assert_no_selector "#{row}[data-used-flash]"
    assert_no_selector "#{row} [data-used-was]", visible: true
    assert_no_selector "#{row} [role=status]"
    assert_selector row, text: "Restock soon"
    assert_selector to_buy_count, text: "1"
  end

  # Oat milk has ~12 days left: buy within 7 days. One box fewer and it is past its buy-by date
  test "To Buy: Used 1 moves the card up to Out Or Buy Now and the group headings follow" do
    home = households(:home)
    milk = supply("Oat milk", "box", 2, 6)
    sign_in

    visit household_supplies_path(home, tab: "to_buy")
    assert_selector "h2", text: "Buy In The Next 7 Days (1)"
    assert_no_selector "h2", text: "Out Or Buy Now"

    find("button[aria-label='Used 1 box: Oat milk']").click
    click_on "✓ Save"
    assert_selector "#card_supply_#{milk.id} [role=status]", text: "Used 1 · 2 → 1 box left", wait: 5
    assert_selector "h2", text: "Out Or Buy Now (1)", wait: 10
    assert_no_selector "h2", text: "Buy In The Next 7 Days"
    assert_selector "#card_supply_#{milk.id}", text: "Restock now · 1 box left"
  end
end
