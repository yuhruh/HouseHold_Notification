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

  test "the picture follows the vehicle's color; no color is today's car (no badge) or scooter" do
    assert_equal "icons/hatchback.png", vehicle_picture("car")
    assert_equal "icons/scooter.png", vehicle_picture("scooter", "")
    assert_equal "icons/vehicles/hatchback_red.png", vehicle_picture("car", "red")
    assert_equal "icons/vehicles/scooter_white.png", vehicle_picture("scooter", "white")
    assert_match "icons/vehicles/hatchback_red", vehicle_icon(Vehicle.new(kind: "car", color: "red"))
    Vehicle::COLORS.each_key do |color|
      %w[car scooter].each { assert Rails.root.join("app/assets/images", vehicle_picture(it, color)).file?, "#{it} in #{color}" }
    end
  end

  test "every body style has its own picture in every color; a car with no style is a hatchback" do
    assert_equal "icons/sedan.png", vehicle_picture("car", nil, "sedan")
    assert_equal "icons/vehicles/sedan_red.png", vehicle_picture("car", "red", "sedan")
    assert_equal "icons/vehicles/hatchback_red.png", vehicle_picture("car", "red", nil)
    assert_equal "icons/vehicles/scooter_red.png", vehicle_picture("scooter", "red", "sedan")
    assert_match "icons/vehicles/sedan_blue", vehicle_icon(Vehicle.new(kind: "car", color: "blue", body_style: "sedan"))
    [ nil, *Vehicle::COLORS.keys ].each do |color|
      Vehicle::BODY_STYLES.each { assert Rails.root.join("app/assets/images", vehicle_picture("car", color, it)).file?, "#{it} in #{color}" }
    end
    assert_equal %w[hatchback sedan suv pickup_truck rv scooter], vehicle_pictures.keys
  end

  test "the Vehicles tab: the first car in its style and color, else the first scooter, else the plain hatchback" do
    home = households(:home)
    assert_equal "hatchback.png", vehicles_tab_picture(home), "no vehicles"
    assert_equal "hatchback.png", vehicles_tab_picture(nil), "no household"
    scooter = make_vehicle(home, kind: "scooter", color: "yellow", nickname: "Cuxi")
    assert_equal "vehicles/scooter_yellow.png", fresh_tab_picture(home), "only a scooter"
    suv = make_vehicle(home, body_style: "suv", color: "silver", nickname: "RAV4")
    assert_equal "vehicles/suv_silver.png", fresh_tab_picture(home), "a car wins over a scooter added before it"
    make_vehicle(home, body_style: "sedan", color: "white", nickname: "Altis")
    assert_equal "vehicles/suv_silver.png", fresh_tab_picture(home), "two cars: the first in Vehicles order"
    suv.update!(color: nil)
    assert_equal "suv.png", fresh_tab_picture(home), "no color: the plain picture"
    suv.update!(archived_at: Time.current)
    assert_equal "vehicles/sedan_white.png", fresh_tab_picture(home), "an archived car doesn't count"
    scooter.update!(color: "red")
    assert_equal "hatchback.png", fresh_tab_picture(households(:parents)), "each household its own"
  end

  def fresh_tab_picture(household)
    @vehicles_tab_pictures = nil
    vehicles_tab_picture(household)
  end
end
