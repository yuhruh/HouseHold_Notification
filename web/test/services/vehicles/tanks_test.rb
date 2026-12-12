require "test_helper"

class Vehicles::TanksTest < ActiveSupport::TestCase
  setup do
    @car = make_vehicle(households(:home))
    @nov08, @nov20, @nov26, @dec01, @dec12 = mock_car_fill_ups(@car)
  end

  test "km/L from full tank to full tank; the top-up's litres go into the next one" do
    tanks = Vehicles::Tanks.new(@car)
    assert_nil tanks.tank(@nov08), "the first full tank has nothing to measure from"
    assert_in_delta 13.2, tanks.tank(@nov20).km_per_litre, 0.05
    assert_nil tanks.tank(@nov26), "a top-up has no km/L of its own"
    assert_equal @dec01, tanks.counted_in(@nov26)
    dec01 = tanks.tank(@dec01)
    assert_equal 385, dec01.km
    assert_equal 27.0, dec01.litres
    assert_in_delta 14.3, dec01.km_per_litre, 0.05
    assert_in_delta 14.6, tanks.tank(@dec12).km_per_litre, 0.05
    assert_in_delta 1.99, tanks.tank(@dec12).cost_per_km, 0.005
  end

  test "the average is all the km over all the litres, and a tank 5% under it is low" do
    tanks = Vehicles::Tanks.new(@car)
    assert_in_delta 1103.0 / 78.5, tanks.average, 0.001
    assert_equal 6, tanks.low_percent(@nov20)
    assert_nil tanks.low_percent(@dec12)
    assert_equal @dec12, tanks.last.fill_up
  end

  test "a fill-up after a missed one isn't measured" do
    @dec12.update!(missed_before: true)
    tanks = Vehicles::Tanks.new(@car)
    assert_nil tanks.tank(@dec12)
    assert_equal @dec01, tanks.last.fill_up
  end
end
