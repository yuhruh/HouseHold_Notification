require "test_helper"

# Restock's "Bought before" chips (restock_pick_controller): a tap fills in that product as it was
# bought last time, its pack size included
class SupplyRestockChipsTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 900 ]

  setup do
    @home = households(:home)
    @supply = @home.supplies.create!(name: "Ciao", unit: "pack", level: 3, level_at: Time.current)
    @supply.purchases.create!(household: @home, purchased_on: @home.today - 9, quantity: 6, total_price: 187, store: "Coupang",
                              product_name: "INABA CIAO 鰹魚 SC-178", left_before: 0, pack_size: 4, pack_unit: "piece")
    @supply.purchases.create!(household: @home, purchased_on: @home.today - 2, quantity: 1, total_price: 398, store: "PX Mart",
                              product_name: "INABA CIAO 560g SC-424", left_before: 2, pack_size: 20, pack_unit: "piece")
  end

  test "tapping a chip fills in the product, number, price, store and pack size from last time" do
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10

    visit new_household_supply_purchase_path(@home, @supply)
    # Opens on the product bought last, with its price
    assert_selector "button[aria-pressed=true]", text: "560g SC-424"
    assert_field "supply_purchase[total_price]", with: "398"
    find("summary", text: /More|更多/).click
    click_on "鰹魚 SC-178"
    assert_equal "INABA CIAO 鰹魚 SC-178", find_field("supply_purchase[product_name]", visible: :all).value
    assert_field "supply_purchase[quantity]", with: "6"
    assert_field "supply_purchase[total_price]", with: "187"
    assert_field "supply_purchase[store]", with: "Coupang"
    assert_field "supply_purchase[pack_size]", with: "4"
    assert_selector "button[aria-pressed=true]", text: "鰹魚 SC-178"

    click_on "560g SC-424"
    assert_field "supply_purchase[pack_size]", with: "20"
    assert_field "supply_purchase[store]", with: "PX Mart"
    assert_selector "button[aria-pressed=true]", count: 1

    # + Other opens the name box, empty
    click_on "+ Other"
    assert_field "supply_purchase[product_name]", with: ""
    fill_in "supply_purchase[product_name]", with: "Something new"
    assert_selector "button[aria-pressed=true]", text: "+ Other"

    # − and + change how many, and the line follows; Not N? opens the count before
    click_on "鰹魚 SC-178"
    find("button[aria-label='One more']").click
    assert_field "supply_purchase[quantity]", with: "7"
    assert_text "3 now + 7 = 10 packs"
    click_on "Not 3?"
    fill_in "supply_purchase[left_before]", with: "5"
    assert_text "5 now + 7 = 12 packs"
    find("button[aria-label='One fewer']").click

    find("form[data-controller~=restock-pick] button[type=submit]").click
    assert_current_path household_supply_path(@home, @supply), wait: 5
    purchase = @supply.purchases.order(:id).last
    assert_equal [ "INABA CIAO 鰹魚 SC-178", 6, 4, "Coupang", 5 ], [ purchase.product_name, purchase.quantity, purchase.pack_size, purchase.store, purchase.left_before ]
  end
end
