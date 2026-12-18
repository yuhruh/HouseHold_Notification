require "test_helper"

class VehicleTest < ActiveSupport::TestCase
  setup { @home = households(:home) }

  test "one car is just Car, and a scooter beside it just Scooter, whatever their models" do
    car = make_vehicle(@home, brand: "Toyota", model: "Corolla Altis", year: 2019)
    scooter = make_vehicle(@home, kind: "scooter", model: "Jog 125")
    assert_equal "汽車", car.reload.display_name
    assert_equal "機車", scooter.reload.display_name
    I18n.with_locale(:en) { assert_equal "Car", Vehicle.find(car.id).display_name }
  end

  test "two cars go by their models, and a nickname always wins" do
    altis = make_vehicle(@home, model: "Corolla Altis")
    fit = make_vehicle(@home, model: "Fit", nickname: "Mom's car")
    names = Vehicle.name_all(@home.vehicles.ordered.to_a).map(&:display_name)
    assert_equal [ "Corolla Altis", "Mom's car" ], names
    assert_equal "Corolla Altis", Vehicle.find(altis.id).display_name
    assert_equal "Mom's car", Vehicle.find(fit.id).display_name
  end

  test "a second car that would share a name asks for a nickname" do
    make_vehicle(@home, model: "Fit")
    second = @home.vehicles.new(kind: "car", fuel: "95", model: "Fit")
    assert_not second.valid?
    assert second.errors.added?(:nickname, :same_name, name: "Fit")
    second.nickname = "Blue Fit"
    assert second.valid?
  end

  test "description tells similar vehicles apart" do
    car = make_vehicle(@home, brand: "Toyota", model: "Corolla Altis", year: 2019, plate: "ABC-1234")
    assert_equal "2019 Toyota Corolla Altis · ABC-1234", car.description
  end

  test "the odometer is the latest fill-up's, or the starting reading" do
    car = make_vehicle(@home)
    assert_equal 41_000, car.odometer
    fill(car, "2026-12-01", 42_180, 19.0, 30.3)
    assert_equal 42_180, car.odometer
  end

  test "a color is one of the ten, or none; it's saved in lower case" do
    car = make_vehicle(@home, color: "Red")
    assert_equal "red", car.reload.color
    assert_nil make_vehicle(@home, kind: "scooter", color: "").reload.color, "None"
    other = @home.vehicles.new(kind: "car", fuel: "95", nickname: "Pink", color: "pink")
    assert_not other.valid?
    assert other.errors.added?(:color, :inclusion, value: "pink")
  end

  test "a car's body style is hatchback, sedan, SUV, pickup, RV or none; a scooter keeps none" do
    assert_equal "sedan", make_vehicle(@home, body_style: "Sedan").reload.body_style
    %w[suv pickup_truck rv].each { assert_equal it, make_vehicle(@home, body_style: it, nickname: it).reload.body_style }
    assert_nil make_vehicle(@home, kind: "scooter", body_style: "sedan").reload.body_style
    van = @home.vehicles.new(kind: "car", fuel: "95", nickname: "Van", body_style: "van")
    assert_not van.valid?
    assert van.errors.added?(:body_style, :inclusion, value: "van")
  end
end
