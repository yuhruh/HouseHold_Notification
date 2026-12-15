require "test_helper"

# Restock in an item of packs of 4 and a box of 40 (restock_pick and pack_size controllers): how many
# is asked in what the product comes in, and the line adds up word by word, or in pieces
class SupplyPackNamesTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 900 ]

  setup do
    @home = households(:home)
    @ciao = @home.supplies.create!(name: "Ciao", kind: "other", unit: "pack", level: 0)
    [ [ 17, "Ciao SC-143", 4, nil ], [ 1, "Ciao 560g", 40, "box" ] ].each do |quantity, product_name, pack_size, pack_name|
      Supplies::LogPurchase.call(@ciao.reload, { quantity:, total_price: 100, purchased_on: @home.today, product_name:, pack_size:, pack_name: }, user: users(:alex))
    end
  end

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  test "counted in packs: the box asks for boxes and adds up as boxes" do
    sign_in
    visit new_household_supply_purchase_path(@home, @ciao)
    click_on "560g"
    assert_selector "label[for=supply_purchase_quantity]", text: "Quantity (boxes)"
    assert_text "17 packs + 1 box now + 1 box = 17 packs + 2 boxes"
    find("summary", text: /More/).click
    assert_equal "box", find_field("supply_purchase[pack_name]").value

    click_on "SC-143"
    assert_selector "label[for=supply_purchase_quantity]", text: "Quantity (packs)"
    assert_text "17 packs + 1 box now + 17 packs = 34 packs + 1 box"
    assert_equal "pack", find_field("supply_purchase[pack_name]").value

    # A new product: what it comes in can be picked, and the label follows
    click_on "+ Other"
    fill_in "supply_purchase[product_name]", with: "Ciao seafood"
    select "a bag", from: "supply_purchase[pack_name]"
    assert_selector "label[for=supply_purchase_quantity]", text: "Quantity (bags)"
    find("form[data-controller~=restock-pick] button[type=submit]").click
    assert_current_path household_supply_path(@home, @ciao), wait: 5
    assert_equal "bag", @ciao.purchases.order(:id).last.pack_name
  end

  test "counted in pieces: = 40 pieces, and a new product opens More for its size" do
    Supplies::CountBy.call(@ciao.reload, to: :pieces)
    sign_in
    visit new_household_supply_purchase_path(@home, @ciao)
    click_on "560g"
    find("input[name='supply_purchase[quantity]']").set("1")
    find("input[name='supply_purchase[quantity]']").send_keys(:tab)
    assert_text "= 40 pieces"
    assert_text "108 now + 40 = 148 pieces"

    click_on "+ Other"
    fill_in "supply_purchase[product_name]", with: "Ciao seafood"
    assert_selector "details[open] input[name='supply_purchase[pack_size]'][required]"
  end
end
