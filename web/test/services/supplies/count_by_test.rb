require "test_helper"

class Supplies::CountByTest < ActiveSupport::TestCase
  SC143 = "Ciao SC-143".freeze
  BOX = "Ciao 560g".freeze

  setup do
    @home = households(:home)
    @alex = users(:alex)
    travel_to Time.zone.local(2026, 12, 1, 10)
    @ciao = @home.supplies.create!(name: "Ciao", kind: "other", unit: "pack", level: 0, guess_days_per_unit: 8, alert_when_left: 2)
  end

  teardown { travel_back }

  def at(day, &) = travel_to(Time.zone.local(2026, 12, day, 10), &)

  def buy(quantity, product, size, day:)
    at(day) do
      Supplies::LogPurchase.call(@ciao.reload, { quantity:, total_price: 100, purchased_on: Date.current, product_name: product, pack_size: size }, user: @alex)
                           .tap { assert it.persisted?, it.errors.full_messages.to_sentence }
    end
  end

  def by_product = @ciao.reload.brands.list.to_h { [ it.key, it.known ] }

  test "a pack of 4 and a box of 40 become pieces, history and all, and back again" do
    buy(5, SC143, 4, day: 1)
    buy(1, BOX, 40, day: 2)
    at(3) { Supplies::RecordCount.used_one(@ciao.reload, user: @alex, product: SC143) }
    assert_equal 5, @ciao.reload.level
    count_by = Supplies::CountBy.new(@ciao)
    assert_equal :pieces, count_by.direction
    assert_equal [ [ SC143, 4, 4, 16 ], [ BOX, 1, 40, 40 ] ].sort, count_by.lines.map { [ it.key, it.packs, it.size, it.pieces ] }.sort

    Supplies::CountBy.call(@ciao, to: :pieces)
    @ciao.reload
    assert_equal [ "piece", "pack", 56 ], [ @ciao.unit, @ciao.packed_in, @ciao.level ]
    assert_equal({ SC143 => 16, BOX => 40 }, by_product)
    assert_equal [ [ 20, 0 ], [ 40, 20 ] ], @ciao.purchases.order(:id).map { [ it.quantity, it.left_before ] }
    assert_equal 4, @ciao.counts.sole.used_count, "the pack used then was 4 pieces"
    assert_equal [ 2, 8 ], [ @ciao.guess_days_per_unit, @ciao.alert_when_left ], "a pack lasted 8 days: a piece 2; alert at 2 packs: 8 pieces"
    assert_equal 5, @ciao.purchases.order(:id).first.unit_price, "NT$100 for 20 pieces"

    # One stick used, then back to packs: the opened pack still counts as one
    at(4) { Supplies::RecordCount.used_one(@ciao.reload, user: @alex, product: SC143) }
    assert_equal :packs, Supplies::CountBy.new(@ciao.reload).direction
    Supplies::CountBy.call(@ciao, to: :packs)
    @ciao.reload
    assert_equal [ "pack", nil, 5 ], [ @ciao.unit, @ciao.packed_in, @ciao.level ]
    assert_equal({ SC143 => 4, BOX => 1 }, by_product)
    assert_equal [ 8, 2 ], [ @ciao.guess_days_per_unit, @ciao.alert_when_left ]
  end

  test "not while a product has no pack size, or the packs hold different things" do
    buy(5, SC143, 4, day: 1)
    buy(2, "Plain", nil, day: 2)
    count_by = Supplies::CountBy.new(@ciao)
    assert_nil count_by.direction
    assert_equal [ "Plain" ], count_by.missing_sizes
    assert_raises(ArgumentError) { Supplies::CountBy.call(@ciao, to: :pieces) }

    @ciao.purchases.find_by(product_name: "Plain").update_columns(pack_size: 6, pack_unit: "roll")
    assert_nil Supplies::CountBy.new(@ciao.reload).direction, "4 pieces and 6 rolls don't add up"
  end
end
