require "test_helper"

# Combining items that count differently: packs of 4 and a box of 40, or one in pieces
class Supplies::CombineUnitsTest < ActiveSupport::TestCase
  SC143 = "Ciao SC-143".freeze

  setup do
    @home = households(:home)
    @alex = users(:alex)
    @ciao = @home.supplies.create!(name: "Ciao", kind: "other", unit: "pack", level: 0)
    @mix = @home.supplies.create!(name: "Ciao 560g", kind: "other", unit: "box", level: 0)
    buy(@ciao, 17, SC143, 4)
    buy(@mix, 1, nil, 40)
  end

  def buy(supply, quantity, product_name, pack_size)
    Supplies::LogPurchase.call(supply.reload, { quantity:, total_price: 100, purchased_on: Date.current, product_name:, pack_size: }, user: @alex)
                         .tap { assert it.persisted?, it.errors.full_messages.to_sentence }
  end

  def units = Supplies::CombineUnits.new(@mix.reload, @ciao.reload)

  test "a box item into a packs item asks, and adds up in pieces" do
    assert units.ask?
    assert units.pieces?
    assert units.keep?
    assert_equal [ 68, 40, 108 ], [ units.target.pieces, units.source.pieces, units.pieces ]
    assert_equal({ "pack" => 17, "box" => 1 }, units.kept_words)

    units.call(to: :pieces, user: @alex)
    @ciao.reload
    assert_equal [ "piece", "pack", 108 ], [ @ciao.unit, @ciao.packed_in, @ciao.level ]
    assert_equal "box", @ciao.pack_word_for("Ciao 560g"), "the box stays a box"
    assert_equal({ 4 => "pack", 40 => "box" }, ApplicationController.helpers.then { it.extend(SupplyPricesHelper) }.supply_pack_amounts(@ciao))
    assert_not Supply.exists?(@mix.id)
  end

  test "kept in packs, the box joins as a box" do
    units.call(to: :packs, user: @alex)
    @ciao.reload
    assert_equal [ "pack", 18 ], [ @ciao.unit, @ciao.level ]
    assert_equal({ SC143 => "pack", "Ciao 560g" => "box" }, [ SC143, "Ciao 560g" ].to_h { [ it, @ciao.pack_word_for(it) ] })
  end

  test "a product with no size is given one for pieces" do
    @mix.purchases.update_all(pack_size: nil, pack_unit: nil)
    assert units.pieces?
    assert_equal({ @mix.id => [ "" ] }, units.missing.transform_keys(&:id))
    assert_nil units.pieces
    assert_raises(ArgumentError) { units.call(to: :pieces, sizes: { @mix.id.to_s => { "" => "1" } }, user: @alex) }
    assert Supply.exists?(@mix.id), "nothing moved"

    units.call(to: :pieces, sizes: { @mix.id.to_s => { "" => "40" } }, user: @alex)
    assert_equal 108, @ciao.reload.level
  end

  test "a source counted in pieces is turned back into boxes to keep packs" do
    Supplies::CountBy.call(@mix.reload, to: :pieces)
    assert units.ask?
    units.call(to: :packs, user: @alex)
    assert_equal [ "pack", 18 ], [ @ciao.reload.unit, @ciao.level ]
  end

  test "into an item counted in pieces there is no keeping packs" do
    Supplies::CountBy.call(@ciao.reload, to: :pieces)
    assert_not units.keep?
    assert_raises(ArgumentError) { units.call(to: :packs, user: @alex) }
    units.call(to: :pieces, user: @alex)
    assert_equal 108, @ciao.reload.level
  end

  test "the same packs of the same size don't ask" do
    other = @home.supplies.create!(name: "Ciao tuna", kind: "other", unit: "pack", level: 0)
    buy(other, 2, nil, 4)
    assert_not Supplies::CombineUnits.new(other.reload, @ciao.reload).ask?
  end
end
