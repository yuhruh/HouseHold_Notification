require "test_helper"

# An item added with "Already had some" has no purchase, and a box size and expiry live on a purchase.
# Edit item › Add what you paid with no How many and no price, and New item › Already had some › More,
# keep them as the details of the stock already there (Supplies::PurchaseDetails.for_stock); the price
# is added later on Edit item (Where to buy's "price not added yet · Add price"), never by Restock
class SupplyDetailsWithoutPurchaseTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    sign_in_as users(:alex)
  end

  # Added with "Already had some" `days` ago: 4 boxes, no purchase
  def had_some(days: 0, level: 4)
    item = nil
    travel_to(days.days.ago) do
      item = @home.supplies.create!(name: "Collagen", kind: "health", unit: "box", level:)
      Supplies::RecordCount.call(item, level, user: users(:alex))
    end
    item.reload
  end

  def edit_params(**purchase)
    { supply: { name: "Collagen", unit: "box" },
      purchase: { purchased_on: @home.today.to_s, quantity: "", total_price: "", store: "", expires_on: "", product_name: "", pack_name: "box", pack_size: "", pack_unit: "piece" }.merge(purchase) }
  end

  test "Edit item: a box size and expiry with no How many are kept with the boxes already there, and shown again" do
    item = had_some(days: 3)
    patch household_supply_path(@home, item), params: edit_params(pack_size: "30", pack_unit: "tablet", expires_on: "2027-06-30")
    assert_redirected_to household_supply_path(@home, item)

    purchase = item.purchases.sole
    assert_equal [ 4, 30, "tablet", Date.new(2027, 6, 30), nil ], [ purchase.quantity, purchase.pack_size, purchase.pack_unit, purchase.expires_on, purchase.total_price ]
    assert_equal @home.today - 3, purchase.purchased_on, "today in the date box, but they were counted 3 days ago: that day"
    assert_equal 4, item.reload.level

    get edit_household_supply_path(@home, item)
    assert_select "input[name='purchase[pack_size]'][value='30']"
    assert_select "input[name='purchase[expires_on]'][value='2027-06-30']"
    assert_select "[aria-labelledby=counted_in_cards]", 1, "now it can switch to tablets"
  end

  test "Edit item: with nothing in stock there is nothing to put them on, so it says so and saves nothing" do
    item = had_some(level: 0)
    patch household_supply_path(@home, item), params: edit_params(pack_size: "30", expires_on: "2027-06-30")
    assert_response :unprocessable_content
    assert_select "ul.bg-red-50", /共有幾個/
    assert_select "input[name='purchase[pack_size]'][value='30']", 1, "what was typed is still there"
    assert_empty item.purchases.reload
  end

  test "Edit item: an empty Add what you paid still saves the item and adds nothing" do
    item = had_some
    patch household_supply_path(@home, item), params: edit_params.deep_merge(supply: { name: "Collagen peptide" })
    assert_redirected_to household_supply_path(@home, item)
    assert_equal "Collagen peptide", item.reload.name
    assert_empty item.purchases
  end

  test "New item › Already had some › More: the box size and expiry are kept, and the Just bought side's are never sent instead" do
    post household_supplies_path(@home), params: {
      stock_source: "had", supply: { name: "Collagen", kind: "health", unit: "box", level: "4" },
      purchase: { quantity: "", total_price: "", pack_size: "12", pack_unit: "piece", pack_name: "box" },
      stock: { pack_size: "30", pack_unit: "tablet", pack_name: "box", expires_on: "2027-06-30" }
    }
    item = @home.supplies.find_by!(name: "Collagen")
    assert_redirected_to household_supply_path(@home, item)
    purchase = item.purchases.sole
    assert_equal [ 4, 30, "tablet", Date.new(2027, 6, 30), nil ], [ purchase.quantity, purchase.pack_size, purchase.pack_unit, purchase.expires_on, purchase.total_price ]
    assert_equal 4, item.reload.level

    post household_supplies_path(@home), params: { stock_source: "bought", supply: { name: "Wipes", kind: "other", unit: "pack" },
                                                   purchase: { quantity: "2", total_price: "100", pack_size: "", pack_name: "pack" }, stock: { pack_size: "30" } }
    assert_nil @home.supplies.find_by!(name: "Wipes").purchases.sole.pack_size, "the other side's More is never used"
  end

  test "New item: Already had some with no More is just the count, as before" do
    post household_supplies_path(@home), params: { stock_source: "had", supply: { name: "Rice", kind: "food_drink", unit: "bag", level: "2" },
                                                   stock: { pack_size: "", pack_unit: "piece", pack_name: "bag", expires_on: "" } }
    item = @home.supplies.find_by!(name: "Rice")
    assert_empty item.purchases
    assert_equal 2, item.level
  end

  test "price not added yet · Add price opens Edit item on that purchase; the price goes on it, the count stays" do
    item = had_some
    patch household_supply_path(@home, item), params: edit_params(pack_size: "30", pack_unit: "tablet", expires_on: "2027-06-30")
    purchase = item.purchases.sole

    get household_supply_path(@home, item)
    assert_match "還沒有價格", response.body
    assert_select "[data-unpriced]", /4\s*盒 · 還沒填價格/ do
      assert_select "a[href=?]", edit_household_supply_path(@home, item, purchase_id: purchase.id), "補上價格"
    end

    get edit_household_supply_path(@home, item, purchase_id: purchase.id)
    assert_select "input[name='purchase[quantity]'][value='4']"
    patch household_supply_path(@home, item), params: { purchase_id: purchase.id, add_to_ledger: "1",
      supply: { name: "Collagen", unit: "box" },
      purchase: { purchased_on: purchase.purchased_on.to_s, quantity: "4", total_price: "1200", store: "", expires_on: "2027-06-30", product_name: "", pack_name: "box", pack_size: "30", pack_unit: "tablet" } }
    assert_redirected_to household_supply_path(@home, item)
    purchase.reload
    assert_equal [ 1200, 4, 30 ], [ purchase.total_price.to_i, purchase.quantity, purchase.pack_size ]
    assert purchase.record, "Also add to Ledger made the expense"
    assert_equal [ 4, 1 ], [ item.reload.level, item.purchases.count ], "no stock added"

    get household_supply_path(@home, item)
    assert_select "[data-unpriced]", 0
  end
end
