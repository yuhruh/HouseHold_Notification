require "test_helper"

class FillUpTest < ActiveSupport::TestCase
  setup do
    @home = households(:home)
    @car = make_vehicle(@home)
  end

  test "paid is the pump total less a per-litre discount, to whole NT$" do
    fill_up = fill(@car, "2026-12-12", 42_566, 26.4, 30.1)
    assert_equal 795, fill_up.pump_total
    assert_equal 26, fill_up.discount_amount
    assert_equal 769, fill_up.paid
    assert_equal 26, fill_up.saved
    assert_in_delta 29.13, fill_up.paid_per_litre, 0.01
    assert_equal "TWD", fill_up.currency
  end

  test "a discount on the total comes off once" do
    fill_up = fill(@car, "2026-11-26", 41_990, 8.0, 30.3, discount: 10, mode: "total", full: false)
    assert_equal 232, fill_up.paid
    assert_in_delta 1.25, fill_up.discount_per_litre, 0.001
  end

  test "the receipt's own total wins when typed over, and what it saved follows from it" do
    fill_up = fill(@car, "2026-12-12", 42_566, 26.4, 30.1, paid: 770, paid_edited: true)
    assert_equal 770, fill_up.paid
    assert_equal 25, fill_up.saved
    fill_up.update!(paid_edited: false)
    assert_equal 769, fill_up.paid, "un-editing goes back to the worked-out total"
  end

  test "no discount: nothing stored, and the kind goes with it" do
    fill_up = fill(@car, "2026-12-12", 42_566, 26.4, 30.1, discount: 0, kind: "Card")
    assert_nil fill_up.discount_value
    assert_nil fill_up.discount_kind
    assert_equal 795, fill_up.paid
  end

  test "a discount larger than the pump total is refused" do
    fill_up = @car.fill_ups.new(household: @home, filled_on: Date.current, odometer: 42_000, litres: 2, unit_price: 30, fuel: "95", discount_value: 100, discount_mode: "total")
    assert_not fill_up.valid?
    assert fill_up.errors.added?(:discount_value, :more_than_total)
  end

  test "a discount kind takes the spelling already used" do
    fill(@car, "2026-12-01", 42_180, 19.0, 30.3, kind: "LINE Points")
    assert_equal "LINE Points", fill(@car, "2026-12-12", 42_566, 26.4, 30.1, kind: "line points").discount_kind
  end

  test "the same e-invoice can't be added twice in a household" do
    fill(@car, "2026-12-01", 42_180, 19.0, 30.3, invoice_no: "AB12345678")
    dup = @car.fill_ups.new(household: @home, filled_on: Date.current, odometer: 42_500, litres: 10, unit_price: 30, fuel: "95", invoice_no: "ab12345678")
    assert_not dup.valid?
    assert dup.errors.added?(:invoice_no, :taken, value: "AB12345678")
  end

  test "a vehicle or payment method from another household is refused" do
    other = make_vehicle(households(:parents))
    fill_up = @home.fill_ups.new(vehicle: other, filled_on: Date.current, odometer: 1, litres: 1, unit_price: 30, fuel: "95")
    assert_not fill_up.valid?
    assert fill_up.errors.added?(:vehicle, :invalid)
  end

  test "a typed Total works out the litres from the price, or the price from the litres; with both, it's only a check" do
    base = { household: @home, filled_on: Date.current, odometer: 42_900, fuel: "95", typed_total: 1098 }
    by_price = @car.fill_ups.new(**base, unit_price: 31.2)
    assert by_price.valid?
    assert_equal [ 35.19, 1098 ], [ by_price.litres.to_f, by_price.pump_total ]

    by_litres = @car.fill_ups.new(**base, litres: 35.19)
    assert by_litres.valid?
    assert_equal 31.2, by_litres.unit_price.to_f

    both = @car.fill_ups.new(**base, litres: 30, unit_price: 30)
    assert both.valid?
    assert_equal 900, both.pump_total
  end

  test "a station's discount is remembered by name (case and spaces aside) and self-service" do
    assert_equal "中油 民生站|1", FillUp.station_key(" 中油  民生站 ", true)
    assert_equal "cpc|0", FillUp.station_key("CPC", false)
  end
end
