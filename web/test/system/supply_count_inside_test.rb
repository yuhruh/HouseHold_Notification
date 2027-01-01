require "test_helper"

# An item counted in boxes, bought in boxes of 30 pieces: the Used menu's amber "Count the 30 pieces
# in a box too" (Supplies::UsedButtonsController, count=pieces) on the All list and on the item page,
# "Used 1 box" staying the button, and Undo back to boxes
class SupplyCountInsideSystemTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["UNIT_SHOTS"]

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  setup do
    @home = households(:home)
    @item = @home.supplies.create!(name: "Black maca", kind: "health", unit: "box", level: 0)
    Supplies::LogPurchase.call(@item, { quantity: 4, total_price: 1200, purchased_on: @home.today - 10, pack_size: 30, pack_unit: "piece" }, user: users(:alex))
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  test "desktop All list: the menu line switches the row, Used 1 box stays, Undo goes back" do
    page.driver.browser.manage.window.resize_to(1280, 900)
    visit household_supplies_path(@home, tab: "all")
    row = find("##{ActionView::RecordIdentifier.dom_id(@item, :row)}")
    row.find("summary[aria-label='Used 1 box: Black maca']").click
    assert_selector "[data-count-inside]", text: "4 boxes · 120 pieces. “Used 1 box” stays the button."
    page.scroll_to(find("[data-count-inside]"), align: :center) if SHOTS
    shot "11-list-menu"
    find("[data-count-inside]").click

    row = find("##{ActionView::RecordIdentifier.dom_id(@item, :row)}")
    assert row.has_text?("Counting what's inside too: 4 boxes · 120 pieces", wait: 5)
    assert_equal "Used 1 box", row.find("[data-tip=used_one]").text
    shot "12-list-switched"
    assert_equal [ "piece", 120, true ], @item.reload.then { [ it.unit, it.level, it.used_takes_pack ] }

    row.click_on "Undo"
    assert_selector "##{ActionView::RecordIdentifier.dom_id(@item, :row)}", text: "Back to counting 4 boxes only.", wait: 5
    assert_equal [ "box", 4 ], @item.reload.then { [ it.unit, it.level ] }
  ensure
    page.driver.browser.manage.window.resize_to(390, 844)
  end

  test "phone item page: switch from the menu, then Pieces | Boxes in the menu work as an open box" do
    visit household_supply_path(@home, @item)
    find("summary[aria-label='Used 1 box: Black maca']").click
    find("[data-count-inside]").click
    assert_selector "[data-open-box-line]", text: "Counting what's inside too: 4 boxes · 120 pieces", wait: 5
    shot "13-page-switched"

    # Pieces, this time: the button follows
    find("summary[aria-label='Used 1 box: Black maca']").click
    find("label", text: "Pieces").click
    assert_selector "label", text: "How many pieces did you use?"
    click_on "Save: used 1 piece"
    assert_selector "[data-open-box]", text: "3 boxes + 29 pieces in the open box", wait: 5
    assert_selector "[data-tip=used_one]", text: "Used 1 piece"

    # Boxes: the open one is part used, so it asks which; finishing it takes its 29
    find("summary[aria-label='Used 1 piece: Black maca']").click
    find("label", text: "Boxes (30)").click
    assert_selector "label", text: "Finished the open box"
    click_on "Save: used 1 box"
    assert_selector "[data-open-box]", text: "3 boxes", wait: 5
    assert_equal 90, @item.reload.level
  end
end
