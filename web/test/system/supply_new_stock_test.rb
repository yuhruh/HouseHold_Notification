require "test_helper"

# New item's stock (new_stock_controller): Just bought says what there will be, "Used some already?"
# asks what's left; Already had some asks only for the count
class SupplyNewStockTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 900 ]

  setup do
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
    @home = households(:home)
  end

  test "just bought: all of it, unless Used some already? says how many are left" do
    visit new_household_supply_path(@home)
    fill_in "supply[name]", with: "Cat treats"
    fill_in "purchase[quantity]", with: "6"
    assert_text "You'll have 6: all you bought"
    fill_in "purchase[total_price]", with: "187"
    find("form button[type=submit]").click
    assert_text "Cat treats", wait: 5
    treats = @home.supplies.find_by!(name: "Cat treats")
    assert_equal 6, treats.reload.level
    assert_empty treats.counts

    visit new_household_supply_path(@home)
    fill_in "supply[name]", with: "Paper"
    fill_in "purchase[quantity]", with: "12"
    fill_in "purchase[total_price]", with: "289"
    click_on "Used some already?"
    fill_in "supply[level]", with: "5"
    find("form button[type=submit]").click
    assert_text "Paper", wait: 5
    assert_equal 5, @home.supplies.find_by!(name: "Paper").level
  end

  test "already had some: only the count" do
    visit new_household_supply_path(@home)
    fill_in "supply[name]", with: "Rice"
    find("label", text: "Already had some").click
    assert_no_field "purchase[quantity]"
    fill_in "supply_level_had", with: "3"
    find("form button[type=submit]").click
    assert_text "Rice", wait: 5
    rice = @home.supplies.find_by!(name: "Rice")
    assert_equal [ 3, 0 ], [ rice.level, rice.purchases.count ]
  end
end
