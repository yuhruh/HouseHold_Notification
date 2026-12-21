require "test_helper"

# Edit item › Counted in: packs and boxes, or pieces (Supplies::CountBy)
class SupplyCountedInTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    sign_in_as users(:alex)
    @ciao = @home.supplies.create!(name: "Ciao", kind: "other", unit: "pack", level: 0)
    [ [ 5, "Ciao SC-143", 4 ], [ 1, "Ciao 560g", 40 ] ].each do |quantity, product_name, pack_size|
      Supplies::LogPurchase.call(@ciao.reload, { quantity:, total_price: 200, purchased_on: Date.current, product_name:, pack_size: }, user: users(:alex))
    end
  end

  test "Edit shows both ways with their totals; switching asks first, then counts in pieces" do
    get edit_household_supply_path(@home, @ciao)
    assert_select "[aria-labelledby=counted_in_cards]" do
      assert_select "[aria-current=true]", /6/
      assert_select "a[href=?]", new_household_supply_counted_in_path(@home, @ciao), /60/
    end
    assert_select "select[name='supply[unit]']", 0, "the unit isn't picked from the list while the cards say it"

    get new_household_supply_counted_in_path(@home, @ciao)
    assert_response :success
    assert_select "tbody tr", 2
    assert_select "tfoot", /60/

    post household_supply_counted_in_path(@home, @ciao), params: { to: "pieces" }
    assert_redirected_to household_supply_path(@home, @ciao)
    @ciao.reload
    assert_equal [ "piece", "pack", 60 ], [ @ciao.unit, @ciao.packed_in, @ciao.level ]

    get household_supply_path(@home, @ciao)
    assert_response :success
    assert_select "[data-used-amount-target=chip][data-amount='4']", 1, "a whole pack of 4 at once"

    post household_supply_counted_in_path(@home, @ciao), params: { to: "packs" }
    assert_equal [ "pack", nil, 6 ], @ciao.reload.then { [ it.unit, it.packed_in, it.level ] }
  end

  test "counted in pieces, Restock asks how many packs and saves the pieces in them" do
    Supplies::CountBy.call(@ciao, to: :pieces)
    get new_household_supply_purchase_path(@home, @ciao, product_name: "Ciao SC-143")
    assert_select "input[name='supply_purchase[quantity]'][value='5']", 1, "the last time's 20 pieces were 5 packs"
    post household_supply_purchases_path(@home, @ciao), params: { in_packs: 1, supply_purchase: { quantity: 2, total_price: 90, purchased_on: Date.current, product_name: "Ciao SC-143", left_before: 60 } }
    assert_redirected_to household_supply_path(@home, @ciao)
    assert_equal [ 8, 4 ], @ciao.purchases.order(:id).last.then { [ it.quantity, it.pack_size ] }
    assert_equal 68, @ciao.reload.level
  end

  test "the item page's Used menu switches between boxes and capsules through the same question" do
    collagen = @home.supplies.create!(name: "Collagen", kind: "other", unit: "box", level: 0)
    Supplies::LogPurchase.call(collagen, { quantity: 4, total_price: 1200, purchased_on: Date.current, pack_size: 30, pack_unit: "capsule" }, user: users(:alex))

    get household_supply_path(@home, collagen)
    assert_select "[data-counted-in-toggle]", 1 do
      assert_select "[aria-current=true]", /4/
      assert_select "a[href=?]", new_household_supply_counted_in_path(@home, collagen, from: "item"), /120/
    end
    get household_supplies_path(@home)
    assert_select "[data-counted-in-toggle]", 0, "only on the item page"

    get new_household_supply_counted_in_path(@home, collagen, from: "item")
    assert_select "a[href=?]", household_supply_path(@home, collagen), 1, "Keep goes back to the item page"
    post household_supply_counted_in_path(@home, collagen), params: { to: "pieces" }
    assert_equal [ "capsule", "box", 120 ], collagen.reload.then { [ it.unit, it.packed_in, it.level ] }

    get household_supply_path(@home, collagen)
    assert_select "[data-counted-in-toggle]" do
      assert_select "[aria-current=true]", /120/
      assert_select "a[href=?]", new_household_supply_counted_in_path(@home, collagen, from: "item"), /4/
    end
  end

  test "no toggle for a box nobody has said the size of" do
    plain = @home.supplies.create!(name: "Soap", kind: "other", unit: "box", level: 3)
    get household_supply_path(@home, plain)
    assert_select "[data-counted-in-toggle]", 0
  end

  test "not while a product has no pack size" do
    Supplies::LogPurchase.call(@ciao.reload, { quantity: 1, total_price: 50, purchased_on: Date.current, product_name: "Other" }, user: users(:alex))
    get edit_household_supply_path(@home, @ciao)
    assert_select "[aria-labelledby=counted_in_cards]", 0
    assert_select "select[name='supply[unit]']"
    get new_household_supply_counted_in_path(@home, @ciao)
    assert_redirected_to edit_household_supply_path(@home, @ciao)
    post household_supply_counted_in_path(@home, @ciao), params: { to: "pieces" }
    assert_equal "pack", @ciao.reload.unit
  end
end
