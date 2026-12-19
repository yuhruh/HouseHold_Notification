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

  test "what was paid works out the litres from the price and discount, or the price from typed litres; paid is kept" do
    base = { household: @home, filled_on: Date.current, odometer: 42_900, fuel: "95", paid: 1000, paid_edited: true }
    plain = @car.fill_ups.new(**base, unit_price: 31.2)
    assert plain.valid?
    assert_equal [ 32.05, 1000 ], [ plain.litres.to_f, plain.paid ]

    # NT$0.8 off a litre: 1000 ÷ (31.2 − 0.8)
    per_litre = @car.fill_ups.new(**base, unit_price: 31.2, discount_mode: "per_litre", discount_value: 0.8)
    assert per_litre.valid?
    assert_equal [ 32.89, 1000 ], [ per_litre.litres.to_f, per_litre.paid ]

    # NT$30 off the total: (1000 + 30) ÷ 31.2
    on_total = @car.fill_ups.new(**base, unit_price: 31.2, discount_mode: "total", discount_value: 30)
    assert on_total.valid?
    assert_equal [ 33.01, 1000 ], [ on_total.litres.to_f, on_total.paid ]

    # Litres off the pump: the price is worked out, discount added back
    by_litres = @car.fill_ups.new(**base, litres: 32.89, discount_mode: "per_litre", discount_value: 0.8)
    assert by_litres.valid?
    assert_equal 31.2, by_litres.unit_price.to_f

    both = @car.fill_ups.new(**base, litres: 30, unit_price: 30)
    assert both.valid?
    assert_equal [ 900, 1000 ], [ both.pump_total, both.paid ]
  end

  test "brand and price source are checked" do
    fill_up = @car.fill_ups.new(household: @home, filled_on: Date.current, odometer: 42_900, litres: 1, unit_price: 30, fuel: "95", brand: "shell", price_source: "guess")
    assert_not fill_up.valid?
    assert fill_up.errors.added?(:brand, :inclusion, value: "shell")
    assert fill_up.errors.added?(:price_source, :inclusion, value: "guess")
  end

  test "a station's discount is remembered by name, case and spaces aside" do
    assert_equal "中油 民生站", FillUp.station_key(" 中油  民生站 ")
    assert_equal "cpc", FillUp.station_key("CPC")
  end
end
