require "test_helper"

class Vehicles::SummaryTest < ActiveSupport::TestCase
  setup do
    @home = households(:home)
    @car = make_vehicle(@home)
    mock_car_fill_ups(@car)
    @scooter = make_vehicle(@home, kind: "scooter", start_odometer: 11_892)
    fill(@scooter, "2026-12-01", 12_000, 3.5, 29.2, discount: nil)
    fill(@scooter, "2026-12-10", 12_304, 3.6, 29.0, discount: nil)
    @today = Date.new(2026, 12, 12)
  end

  test "All is every vehicle: spend, km, litres and savings this month" do
    summary = Vehicles::Summary.new(@home, vehicles: [ @car, @scooter ], today: @today)
    assert_equal 769 + 557 + 102 + 104, summary.spent
    assert_equal 232 + 741 + 767, summary.previous_spent
    assert_equal 42_566 - 41_990, summary.km(@car)
    assert_equal 12_304 - 11_892, summary.km(@scooter)
    assert_equal 45, summary.saved
  end

  test "one vehicle's months for the bars, side by side" do
    summary = Vehicles::Summary.new(@home, vehicles: [ @car, @scooter ], today: @today)
    assert_equal 6, summary.months.size
    spend = summary.spend_by_month
    assert_equal [ 0, 0, 0, 0, 1740, 1326 ], spend[@car].map(&:to_i)
    assert_equal [ 0, 0, 0, 0, 0, 206 ], spend[@scooter].map(&:to_i)
  end

  test "discounts by kind this year, and price per litre at the pump and paid" do
    summary = Vehicles::Summary.new(@home, vehicles: [ @car ], period: "year", today: @today)
    assert_equal [ [ "Credit card", 96, 4 ], [ "Station app", 10, 1 ] ], summary.discounts_by_kind.map { [ it[0], it[1].to_i, it[2] ] }
    december = summary.price_by_month("95")[11]
    assert_equal [ 30.2, 29.2 ], december.map(&:to_f)
  end

  test "an archived vehicle still counts in the months it was used" do
    @scooter.update!(archived_at: Time.current)
    summary = Vehicles::Summary.new(@home, vehicles: [ @car, @scooter ], today: @today)
    assert_includes summary.vehicles, @scooter
    later = Vehicles::Summary.new(@home, vehicles: [ @car, @scooter ], today: Date.new(2027, 8, 1))
    assert_not_includes later.vehicles, @scooter
  end

  test "over a range (Export…): a month for each month in it, discounts and km in those dates" do
    summary = Vehicles::Summary.new(@home, vehicles: [ @car, @scooter ], today: @today, range: Date.new(2026, 11, 15)..Date.new(2026, 12, 12))
    assert_equal [ Date.new(2026, 11, 1), Date.new(2026, 12, 1) ], summary.months
    assert_equal 741 + 232 + 557 + 769 + 102 + 104, summary.spent
    assert_equal [ [ "Credit card", 25 + 19 + 26, 3 ], [ "Station app", 10, 1 ] ], summary.discounts_by_kind
    assert_equal 42_566 - 41_463, summary.km(@car)
  end
end
