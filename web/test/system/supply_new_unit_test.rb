require "test_helper"

# "＋ New unit…" at the end of Counted in opens a small box: the word for one and many, how it reads,
# Add (new-unit). And an item counted in tablets, bought in boxes of 30: the open box, the question
# when it's empty, and Tablets | Boxes in the Used menu (Supplies::OpenBox)
class SupplyNewUnitTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["UNIT_SHOTS"]

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  test "phone: ＋ New unit… adds the household's own unit and picks it; Cancel puts the list back" do
    home = households(:home)
    drops = home.supplies.create!(name: "Eye drops", kind: "health", unit: "bottle", level: 2)
    sign_in
    visit edit_household_supply_path(home, drops)

    list = find("select[name='supply[unit]']")
    list.find("option[value='__new__']").select_option
    assert_selector "[data-new-unit-target=box]:not([hidden])"
    assert_equal "bottle", list.value, "the list stays as it was while the box is open"
    within("[data-new-unit-target=box]") { click_on "Cancel" }
    assert_no_selector "[data-new-unit-target=box]:not([hidden])"

    list.find("option[value='__new__']").select_option
    within("[data-new-unit-target=box]") do
      find("[data-new-unit-target=one]").set("drop")
      assert_equal "drops", find("[data-new-unit-target=other]").value, "Many follows One"
      assert_selector "[data-new-unit-target=preview]", text: "Shows as: 1 drop · 30 drops"
      shot "1-new-unit"
      click_on "Add"
    end
    unit = nil
    assert_no_selector "[data-new-unit-target=box]:not([hidden])", wait: 5
    unit = home.supply_units.sole
    assert_equal unit.key, list.value
    assert_selector "select[name='purchase[pack_unit]'] option[value='#{unit.key}']", visible: :all, text: "drops"
    shot "2-picked"
    find("button[type=submit]", text: "Save").click
    assert_selector "[data-tip=used_one]", text: "Used 1 drop", wait: 5
    assert_equal unit.key, drops.reload.unit
  end

  test "phone: tablets out of a box of 30, the empty box's question, and Used 1 box as the button" do
    home = households(:home)
    item = home.supplies.create!(name: "Collagen tablets", kind: "health", unit: "box", level: 0)
    Supplies::LogPurchase.call(item, { quantity: 4, total_price: 1200, purchased_on: home.today - 20, pack_size: 30, pack_unit: "tablet" }, user: users(:alex))
    Supplies::CountBy.call(item.reload, to: :pieces)
    Supplies::RecordCount.call(item.reload, 91, user: users(:alex))
    sign_in
    visit household_supply_path(home, item)

    assert_selector "[data-open-box]", text: "3 boxes + 1 tablet in the open box"
    shot "3-last-tablet"
    find("summary", text: "Used 1 tablet").click
    click_on "Save: used 1 tablet"
    assert_selector "[data-open-box-ask]", text: "The open box is empty. Open a new one?", wait: 5
    assert_selector "[data-open-box]", text: "3 boxes"
    shot "4-asks"
    click_on "Opened a new box"
    assert_selector "[data-open-box-line]", text: "Opened a new box · 2 boxes left unopened", wait: 5
    assert_selector "[data-open-box]", text: "2 boxes + 30 tablets in the open box"
    shot "5-opened"
    find("summary", text: "Used 1 tablet").click
    click_on "Save: used 1 tablet"
    assert_selector "[data-open-box]", text: "2 boxes + 29 tablets in the open box", wait: 5

    # Boxes (30) in the menu: a part-used box is open, so it asks which; a whole new one takes 30
    find("summary[aria-label='Used 1 tablet: Collagen tablets']").click
    find("label", text: "Boxes (30)").click
    assert_selector "label", text: "How many boxes did you use?"
    assert_selector "label", text: "Finished the open box"
    shot "6-menu"
    find("label", text: "Used a whole new box").click
    shot "7-which-box"
    click_on "Save: used 1 box"
    assert_selector "[data-open-box]", text: "1 box + 29 tablets in the open box", wait: 5
    assert_equal 59, item.reload.level
    assert_selector "[data-tip=used_one]", text: "Used 1 box"
    assert item.reload.used_takes_pack, "saved in boxes: Used 1 box is the button now"
    shot "8-used-box"
  end
end
