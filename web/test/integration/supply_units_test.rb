require "test_helper"

# A household's own units (＋ New unit…, SupplyUnitsController) and the open box of an item counted in
# pieces and bought in boxes of one size (Supplies::OpenBox): "3 boxes + 12 tablets in the open box",
# "The open box is empty. Open a new one?", and "Used 1 box" as the main button
class SupplyUnitsTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    sign_in_as users(:alex)
  end

  test "a new unit is saved for the household, read in its words, and never added twice" do
    post household_supply_units_path(@home), params: { one: "drop", other: "drops" }, as: :json
    assert_response :created
    unit = @home.supply_units.sole
    assert_equal({ "key" => unit.key, "label" => "drops", "added" => true }, response.parsed_body)

    post household_supply_units_path(@home), params: { one: "Drops", other: "" }, as: :json
    assert_response :ok
    assert_equal [ unit.key, false ], response.parsed_body.values_at("key", "added"), "the same word, in any case, is the one already there"
    post household_supply_units_path(@home), params: { one: "錠" }, as: :json
    assert_equal "tablet", response.parsed_body["key"], "a built-in unit's word in either language picks it"
    post household_supply_units_path(@home), params: { one: "box", inside: true }, as: :json
    assert_response :unprocessable_content, "a box can't be inside a box"
    post household_supply_units_path(@home), params: { one: " " }, as: :json
    assert_response :unprocessable_content
    assert_equal 1, @home.supply_units.count

    item = @home.supplies.create!(name: "Eye drops", kind: "health", unit: unit.key, level: 3)
    get household_supply_path(@home, item)
    assert_select "h1 + p", /drop/
    assert_select "[data-tip=used_one]", /1 drop\z/
    get edit_household_supply_path(@home, item)
    assert_select "select[name='supply[unit]'][data-unit-list=counted_in] option[value=?][selected]", unit.key, text: "drops"
    assert_select "[data-controller~=new-unit][data-new-unit-url-value=?]", household_supply_units_path(@home)
  end

  test "another household never sees or uses a household's unit, and viewers can't add one" do
    unit = @home.supply_units.create!(one: "drop", other: "drops")
    other = households(:parents)
    refute other.supplies.new(name: "X", unit: unit.key, level: 0).valid?
    refute Supplies::Units.counted_in(other).include?(unit.key)

    sign_in_as users(:google_only)
    post household_supply_units_path(@home), params: { one: "pill" }, as: :json
    assert_response :forbidden
  end

  test "counted in tablets, a box of 30: boxes and the open one, and a new box asked for once it's empty" do
    item = tablets(left: 120)
    get household_supply_path(@home, item)
    assert_select "[data-open-box]", /4\s*盒/
    assert_select "[data-open-box] + div div", 4, "a piece of the bar per box"
    assert_select "p", /沒有開封的盒/

    post household_supply_counts_path(@home, item), params: { used_one: 1 }, as: :turbo_stream
    assert_match "開了新的一盒，裡面還有 29 錠", response.body
    get household_supply_path(@home, item)
    assert_select "[data-open-box]", /3\s*盒.*開封的那盒還有 29 錠/m
    assert_select "[data-open-box-ask]", 0

    post household_supply_counts_path(@home, item), params: { used_one: 1, amount: 29 }, as: :turbo_stream
    assert_select "[data-open-box-ask]", /開封的那盒用完了/
    post household_supply_open_box_path(@home, item), as: :turbo_stream
    assert_select "[data-open-box]", /2\s*盒.*開封的那盒還有 30 錠/m
    assert_select "[data-open-box-line]", /還有 2 盒 沒開/
    assert item.reload.box_opened_at

    delete household_supply_open_box_path(@home, item), as: :turbo_stream
    assert_select "[data-open-box]", /3\s*盒/
    assert_select "[data-open-box-line]", /已復原/
    get household_supply_path(@home, item)
    assert_select "[data-open-box-ask]", 1, "back to asking"
  end

  test "Not yet hides the question and the morning digest reminds once" do
    item = tablets(left: 91)
    post household_supply_counts_path(@home, item), params: { used_one: 1 }, as: :turbo_stream
    get household_supply_path(@home, item)
    assert_select "[data-open-box-ask]", 1

    post household_supply_open_box_path(@home, item), params: { later: 1 }, as: :turbo_stream
    assert_select "[data-open-box-ask]", 0
    assert_select "[data-open-box-line]", /明天早上/

    assert_empty Supplies::Alerts.call(@home).select { it.kind == :open_box }, "not the same day"
    lines = Supplies::Alerts.call(@home, today: @home.today + 1).select { it.kind == :open_box }
    assert_equal 1, lines.size
    I18n.with_locale(:en) { assert_equal "Tablets: the open box is empty. Open a new one: 3 boxes left.", lines.first.text }
    assert_empty Supplies::Alerts.call(@home, today: @home.today + 2).select { it.kind == :open_box }, "once"
  end

  test "Used 1 box as the main button: the ⌄ menu swaps it, and with a part-used box it asks which box" do
    item = tablets(left: 102)
    get household_supply_path(@home, item)
    assert_select "[data-tip=used_one]", /1 錠/
    assert_select "button[data-used-button][name=takes][value=pack][formaction=?]", household_supply_used_button_path(@home, item)

    post household_supply_used_button_path(@home, item), params: { takes: "pack" }, as: :turbo_stream
    assert item.reload.used_takes_pack
    assert_select "[data-tip=used_one]", /1 盒/
    assert_select "[data-open-box-line]", /按鈕已改成「用掉 1 盒」/

    get household_supply_path(@home, item)
    assert_select "form[data-action~='submit->used-ask#ask'] input[name=amount][value='12']", 1, "the main button: finish the open box (12 left)"
    assert_select "[data-used-ask-target=panel]" do
      assert_select "form input[name=amount][value='12']", 1
      assert_select "form input[name=amount][value='30']", 1
      assert_select "button", /用完開封的那盒/
      assert_select "button", /用了整整一盒新的/
    end
    post household_supply_counts_path(@home, item), params: { used_one: 1, amount: 30 }, as: :turbo_stream
    assert_equal 72, item.reload.level

    patch household_supply_path(@home, item), params: { supply: { used_takes_pack: "0" } }
    refute item.reload.used_takes_pack, "Edit item's setting turns it back"
    get edit_household_supply_path(@home, item)
    assert_select "input[type=radio][name='supply[used_takes_pack]']", 2
  end

  test "two products of different sizes have no one open box" do
    item = tablets(left: 120)
    Supplies::LogPurchase.call(item.reload, { quantity: 50, total_price: 100, purchased_on: @home.today, product_name: "Big tub", pack_size: 50, pack_unit: "tablet", pack_name: "box" }, user: users(:alex))
    get household_supply_path(@home, item.reload)
    assert_select "[data-open-box]", 0
  end

  private

  # "Tablets", bought as 4 boxes of 30 and counted in tablets, `left` of them left
  def tablets(left:)
    item = @home.supplies.create!(name: "Tablets", kind: "health", unit: "box", level: 0)
    Supplies::LogPurchase.call(item, { quantity: 4, total_price: 1200, purchased_on: @home.today - 30, pack_size: 30, pack_unit: "tablet" }, user: users(:alex))
    Supplies::CountBy.call(item.reload, to: :pieces)
    Supplies::RecordCount.call(item.reload, left, user: users(:alex)) unless left == 120
    item.reload
  end
end
