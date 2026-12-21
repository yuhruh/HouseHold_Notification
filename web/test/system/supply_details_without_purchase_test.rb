require "test_helper"

# The screenshot's steps: an item added with "Already had some", Edit item › Add what you paid with a
# box of 30 tablets and no How many, Save, Edit again: still there. And New item's two stock sides,
# each with its own pack size, switching between them (Supplies::PurchaseDetails.for_stock)
class SupplyDetailsWithoutPurchaseSystemTest < ActionDispatch::SystemTestCase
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

  test "phone: Edit item keeps a box of 30 tablets with no How many, and Add price points back to it" do
    home = households(:home)
    item = home.supplies.create!(name: "Collagen", kind: "health", unit: "box", level: 4)
    Supplies::RecordCount.call(item, 4, user: users(:alex))
    sign_in
    visit edit_household_supply_path(home, item)

    find("summary", text: "Add what you paid").click
    find("input[name='purchase[pack_size]']").set("30")
    find("select[name='purchase[pack_unit]']").find("option[value=tablet]").select_option
    find("button[type=submit]", text: "Save").click
    assert_selector "[data-unpriced]", text: "4 boxes · price not added yet · Add price", wait: 5
    page.scroll_to(find("[data-unpriced]"), align: :center) if SHOTS
    shot "9-add-price"
    assert_equal [ 4, 30, "tablet" ], item.reload.purchases.sole.then { [ it.quantity, it.pack_size, it.pack_unit ] }

    visit edit_household_supply_path(home, item)
    assert_equal "30", find("input[name='purchase[pack_size]']").value
    assert_selector "[aria-labelledby=counted_in_cards]", text: "Tablets"
  end

  test "phone: New item › Already had some › More keeps its own pack size, after switching sides" do
    home = households(:home)
    sign_in
    visit new_household_supply_path(home)
    find("input[name='supply[name]']").set("Collagen")
    find("select[name='supply[unit]']").find("option[value=box]").select_option

    find("label", text: "Already had some").click
    find("#supply_level_had").set("4")
    find("summary", text: "More: pack size, expiry").click
    find("input[name='stock[pack_size]']").set("30")
    find("select[name='stock[pack_unit]']").find("option[value=tablet]").select_option
    find("label", text: "Just bought").click
    find("label", text: "Already had some").click
    assert_equal "box", find("select[name='stock[pack_name]']").value, "it comes in what it's counted in"
    shot "10-new-had-more"
    find("button[type=submit]", text: "Save").click
    assert_selector "[data-unpriced]", text: "4 boxes · price not added yet", wait: 5

    purchase = home.supplies.find_by!(name: "Collagen").purchases.sole
    assert_equal [ 4, 30, "tablet", nil ], [ purchase.quantity, purchase.pack_size, purchase.pack_unit, purchase.pack_name ]
  end
end
