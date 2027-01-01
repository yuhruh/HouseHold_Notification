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

  test "錠 | 盒 in the Used menu: boxes take the open box's rest first, the one saved with becomes the button" do
    item = tablets(left: 102)
    counts = household_supply_counts_path(@home, item)
    get household_supply_path(@home, item)
    assert_select "[data-tip=used_one]", /1 錠/
    assert_select "form[data-controller=used-pick][data-used-pick-size-value='30'][data-used-pick-first-value='12']" do
      assert_select "input[name=unit][value=piece][checked]", 1
      assert_select "input[name=unit][value=pack]:not([checked])", 1
      assert_select "label", /盒（30）/
      # 3 boxes + 12 in the open one: in boxes it asks which one was first
      assert_select "[data-used-pick-target=boxes][hidden]" do
        assert_select "input[name=box][value=open][checked][data-pieces='12']", 1
        assert_select "input[name=box][value=new][data-pieces='30']", 1
        assert_select "*", /用完開封的那盒/
        assert_select "*", /用了整整一盒新的/
      end
      assert_select "button[data-used-button]", 0, "no ⇄ swap line any more"
    end

    # A whole new box: 30, and 盒 is the button from now on
    post counts, params: { used_one: 1, amount: 1, unit: "pack", box: "new" }, as: :turbo_stream
    assert_equal [ 72, true ], [ item.reload.level, item.used_takes_pack ]
    assert_select "turbo-stream[target=forecast_supply_#{item.id}] [data-tip=used_one]", /1 盒/
    get household_supply_path(@home, item)
    assert_select "input[name=unit][value=pack][checked]", 1
    assert_select "[data-used-pick-target=boxes]:not([hidden])", 1

    # 2 boxes with 12 left in the open one: 12 + 30
    post counts, params: { used_one: 1, amount: 2, unit: "pack" }, as: :turbo_stream
    assert_equal 30, item.reload.level
    # More boxes than there are: refused, the button stays
    assert_no_difference -> { item.counts.count } do
      post counts, params: { used_one: 1, amount: 2, unit: "pack" }, as: :turbo_stream
    end
    assert_response :unprocessable_content
    assert item.reload.used_takes_pack
    # In 錠: the button goes back to 錠
    post counts, params: { used_one: 1, amount: 3, unit: "piece" }, as: :turbo_stream
    assert_equal [ 27, false ], [ item.reload.level, item.used_takes_pack ]

    patch household_supply_path(@home, item), params: { supply: { used_takes_pack: "1" } }
    assert item.reload.used_takes_pack, "Edit item's setting sets it too"
    get edit_household_supply_path(@home, item)
    assert_select "input[type=radio][name='supply[used_takes_pack]']", 2
  end

  test "two products of different sizes have no one open box" do
    item = tablets(left: 120)
    Supplies::LogPurchase.call(item.reload, { quantity: 50, total_price: 100, purchased_on: @home.today, product_name: "Big tub", pack_size: 50, pack_unit: "tablet", pack_name: "box" }, user: users(:alex))
    get household_supply_path(@home, item.reload)
    assert_select "[data-open-box]", 0
  end

  test "counted in boxes of 30: the ⌄ menu counts what's inside too, keeps Used 1 box, and Undo goes back" do
    item = maca
    get household_supply_path(@home, item)
    assert_select "button[data-count-inside][name=count][value=pieces][formaction=?]", household_supply_used_button_path(@home, item) do
      assert_select "*", /也計算每盒裡的 30 個/
      assert_select "*", /4 盒 · 120 個/
    end
    get edit_household_supply_path(@home, item)
    assert_select "[data-pieces-hint]", /開封的那盒/

    post household_supply_used_button_path(@home, item), params: { count: "pieces" }, as: :turbo_stream
    item.reload
    assert_equal [ "piece", "box", 120, true ], [ item.unit, item.packed_in, item.level, item.used_takes_pack ]
    assert_select "[data-tip=used_one]", /1 盒/
    assert_select "[data-open-box-line]", /也計算裡面的數量了：4 盒 · 120 個/
    assert_select "[data-count-inside]", 0

    get household_supply_path(@home, item)
    assert_select "input[name=unit][value=pack][checked]", 1, "now the menu has 個 | 盒, like any open-box item"
    post household_supply_counts_path(@home, item), params: { used_one: 1, amount: 30 }, as: :turbo_stream
    post household_supply_counts_path(@home, item), params: { used_one: 1 }, as: :turbo_stream
    assert_equal 89, item.reload.level, "a whole box, then 1 piece"
    get household_supply_path(@home, item)
    assert_select "[data-open-box]", /2 盒/

    post household_supply_used_button_path(@home, item), params: { count: "packs" }, as: :turbo_stream
    item.reload
    assert_equal [ "box", nil, 3, false ], [ item.unit, item.packed_in, item.level, item.used_takes_pack ], "the opened box counts as one"
    assert_select "[data-open-box-line]", /改回只算3 盒了/
  end

  test "no Count what's inside line for two sizes, two brands, or a viewer; and a refused switch changes nothing" do
    item = maca
    Supplies::LogPurchase.call(item.reload, { quantity: 1, total_price: 500, purchased_on: @home.today, pack_size: 60, pack_unit: "piece" }, user: users(:alex))
    get household_supply_path(@home, item.reload)
    assert_select "[data-count-inside]", 0
    get edit_household_supply_path(@home, item)
    assert_select "[data-pieces-hint]", 0

    post household_supply_used_button_path(@home, item), params: { count: "pieces" }, as: :turbo_stream
    assert_response :unprocessable_content
    assert_equal "box", item.reload.unit

    other = maca(name: "Maca 2")
    Supplies::LogPurchase.call(other.reload, { quantity: 1, total_price: 500, purchased_on: @home.today, product_name: "Other brand", pack_size: 30, pack_unit: "piece" }, user: users(:alex))
    get household_supply_path(@home, other.reload)
    assert_select "[data-count-inside]", 0
  end

  private

  # Counted in boxes, bought as 4 boxes of 30 pieces (no brand), none used
  def maca(name: "Maca")
    item = @home.supplies.create!(name:, kind: "health", unit: "box", level: 0)
    Supplies::LogPurchase.call(item, { quantity: 4, total_price: 1200, purchased_on: @home.today - 10, pack_size: 30, pack_unit: "piece" }, user: users(:alex))
    item.reload
  end

  # "Tablets", bought as 4 boxes of 30 and counted in tablets, `left` of them left
  def tablets(left:)
    item = @home.supplies.create!(name: "Tablets", kind: "health", unit: "box", level: 0)
    Supplies::LogPurchase.call(item, { quantity: 4, total_price: 1200, purchased_on: @home.today - 30, pack_size: 30, pack_unit: "tablet" }, user: users(:alex))
    Supplies::CountBy.call(item.reload, to: :pieces)
    Supplies::RecordCount.call(item.reload, left, user: users(:alex)) unless left == 120
    item.reload
  end
end
