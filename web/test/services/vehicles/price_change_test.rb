require "test_helper"

class Vehicles::PriceChangeTest < ActiveSupport::TestCase
  setup do
    @home = households(:home)
    @car = make_vehicle(@home)
    @nov08, @nov20, @nov26, @dec01, @dec12 = mock_car_fill_ups(@car)
    @changes = Vehicles::PriceChange.new(@home.fill_ups.to_a)
  end

  test "the first fill-up of a fuel has nothing to compare with" do
    assert_nil @changes[@nov08]
  end

  test "paid per litre after the discount, against the last fill-up of the same fuel" do
    dec12 = @changes[@dec12]
    assert_equal(-0.2, dec12.delta)
    assert_equal :down, dec12.direction
    assert_equal :pump, dec12.reason
  end

  test "the pump price the same but a smaller discount says so" do
    dec01 = @changes[@dec01]
    assert_equal 0.3, dec01.delta
    assert_equal :up, dec01.direction
    assert_equal :discount, dec01.reason
    assert dec01.discount_smaller?
  end

  test "under NT$0.1 is the same; another fuel is never compared" do
    assert_equal :same, @changes[@nov20].direction
    assert_nil @changes[@nov20].reason
    scooter = make_vehicle(@home, kind: "scooter")
    first92 = fill(scooter, "2026-12-13", 12_000, 3.6, 29.0, discount: nil)
    assert_nil Vehicles::PriceChange.new(@home.fill_ups.reload.to_a)[first92]
  end
end
