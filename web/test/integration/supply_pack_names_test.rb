require "test_helper"

# What each product comes in (a pack of 4, a box of 40) in one item, and the question about pieces
class SupplyPackNamesTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    sign_in_as users(:alex)
    @ciao = @home.supplies.create!(name: "Ciao", kind: "other", unit: "pack", level: 0)
    buy(17, "Ciao SC-143", 4)
    buy(1, "Ciao 560g", 40, pack_name: "box")
  end

  def buy(quantity, product_name, pack_size, **more)
    Supplies::LogPurchase.call(@ciao.reload, { quantity:, total_price: 100, purchased_on: Date.current, product_name:, pack_size:, **more }, user: users(:alex))
                         .tap { assert it.persisted?, it.errors.full_messages.to_sentence }
  end

  test "the item's own word isn't kept; another is" do
    assert_equal [ nil, "box" ], @ciao.purchases.order(:id).pluck(:pack_name)
    assert_equal "box", @ciao.reload.pack_name_for("Ciao 560g")
  end

  test "the item page names the box a box and asks about pieces" do
    get household_supply_path(@home, @ciao)
    assert_match "17 包 + 1 盒", response.body
    assert_select "li span.text-right", text: /1 盒\s*（40 個）/
    assert_match "每盒 NT$100", response.body
    assert_select "details label", text: /Ciao 560g\s*盒/, count: 1
    assert_select "details label", text: /Ciao SC-143\s*包/, count: 1
    assert_select "a[href=?]", new_household_supply_counted_in_path(@home, @ciao, from: "item"), "改成以個數計算（108）"

    post household_supply_keep_packs_path(@home, @ciao)
    assert_redirected_to household_supply_path(@home, @ciao)
    get household_supply_path(@home, @ciao)
    assert_select "a[href=?]", new_household_supply_counted_in_path(@home, @ciao, from: "item"), 0
  end

  test "counted in pieces: each product's own word, and Used offers its size with it" do
    Supplies::CountBy.call(@ciao.reload, to: :pieces)
    get household_supply_path(@home, @ciao)
    assert_match "約 17 包 + 1 盒", response.body
    assert_select "li span.text-right", text: /40 個\s*（1 盒）/
    assert_select "[data-brand-use-panel] form:has(input[name=amount][value='40']) button", /40\s*一盒/
    assert_select "[data-brand-use-panel] form:has(input[name=amount][value='4']) button", /4\s*一包/
  end

  test "Restock asks in what the product comes in, and counted in pieces needs a size" do
    get new_household_supply_purchase_path(@home, @ciao, product_name: "Ciao 560g")
    assert_select "label[for=supply_purchase_quantity]", "數量（盒）"
    assert_select "select[name='supply_purchase[pack_name]'] option[selected]", "一盒"
    assert_select "form[data-restock-pick-stock-value=?]", { "pack" => 17, "box" => 1 }.to_json

    post household_supply_purchases_path(@home, @ciao), params: { supply_purchase: { quantity: 1, total_price: 398, purchased_on: Date.current, product_name: "CIAO 海鮮", left_before: 18, pack_size: 20, pack_name: "bag" } }
    assert_equal [ "bag", 20 ], @ciao.purchases.order(:id).last.then { [ it.pack_name, it.pack_size ] }

    Supplies::CountBy.call(@ciao.reload, to: :pieces)
    post household_supply_purchases_path(@home, @ciao), params: { in_packs: 1, supply_purchase: { quantity: 1, total_price: 100, purchased_on: Date.current, product_name: "New one", left_before: 128 } }
    assert_response :unprocessable_content
    assert_match "請填一包有幾個", response.body
    post household_supply_purchases_path(@home, @ciao), params: { in_packs: 1, supply_purchase: { quantity: 1, total_price: 100, purchased_on: Date.current, product_name: "Ciao 560g", left_before: 128 } }
    assert_equal [ 40, "box" ], @ciao.purchases.order(:id).last.then { [ it.quantity, it.pack_name ] }
  end

  test "Combine asks how to count a box item and a packs item together" do
    mix = @home.supplies.create!(name: "Mix", kind: "other", unit: "box", level: 0)
    Supplies::LogPurchase.call(mix, { quantity: 1, total_price: 398, purchased_on: Date.current, pack_size: 40 }, user: users(:alex))
    get new_household_supply_combine_path(@home, @ciao)
    assert_select "a[href=?]", new_household_supply_combine_path(@home, @ciao, from: mix.id)

    get new_household_supply_combine_path(@home, @ciao, from: mix.id)
    assert_select "tfoot", /148 個/
    assert_select "button[name=count_in][value=pieces]", "合併，以 148 個 計算"
    assert_select "button[name=count_in][value=packs]", "合併，維持 17 包 + 2 盒"

    post household_supply_combine_path(@home, @ciao), params: { from: mix.id }
    assert_redirected_to new_household_supply_combine_path(@home, @ciao, from: mix.id)
    post household_supply_combine_path(@home, @ciao), params: { from: mix.id, count_in: "pieces" }
    assert_redirected_to household_supply_path(@home, @ciao)
    assert_equal [ "piece", 148 ], @ciao.reload.then { [ it.unit, it.level ] }
  end
end
