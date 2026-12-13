require "test_helper"

class VehiclesHelperTest < ActionView::TestCase
  # Stands in for Vehicles::Tanks: its measured tanks, oldest first
  FakeTanks = Struct.new(:list) do
    def tanks = list.each_with_index.to_h { |tank, i| [ i, tank ] }
    def last = list.last
  end

  def tank(km, litres) = Vehicles::Tanks::Tank.new(fill_up: nil, km: km.to_d, litres: litres.to_d, paid: 0)

  test "tank_status: none before a measured tank, first with one" do
    assert_equal [ :none, nil, nil ], tank_status(FakeTanks.new([]))
    status, kml, usual = tank_status(FakeTanks.new([ tank(400, 32) ]))
    assert_equal :first, status
    assert_in_delta 12.5, kml
    assert_nil usual
  end

  test "tank_status: better, worse or usual against the tanks before, 3% either way" do
    before = [ tank(384, 30), tank(384, 30) ] # 12.8 km/L
    assert_equal :better, tank_status(FakeTanks.new(before + [ tank(396, 30) ])).first # 13.2
    assert_equal :worse, tank_status(FakeTanks.new(before + [ tank(348, 30) ])).first  # 11.6
    status, _, usual = tank_status(FakeTanks.new(before + [ tank(387, 30) ]))          # 12.9
    assert_equal :usual, status
    assert_in_delta 12.8, usual
  end

  test "tank_chip says it in words and an arrow" do
    assert_includes tank_chip(:better, 12.8), "▲"
    assert_includes tank_chip(:worse, 12.8), "▼"
    assert_nil tank_chip(:first, nil)
  end
end
