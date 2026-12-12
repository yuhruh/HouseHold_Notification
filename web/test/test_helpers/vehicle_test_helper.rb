# A car and its fill-ups, as on the Vehicles mock-ups (made-up numbers): Nov 08, Nov 20, a top-up on
# Nov 26, Dec 01 and Dec 12, 95 with NT$1 off each litre by credit card (the top-up NT$10 off the total)
module VehicleTestHelper
  def make_vehicle(household, kind: "car", **attributes)
    household.vehicles.create!(kind:, fuel: kind == "car" ? "95" : "92", start_odometer: 41_000, **attributes)
  end

  def fill(vehicle, on, odometer, litres, price, discount: 1.0, mode: "per_litre", kind: "Credit card", full: true, **rest)
    vehicle.fill_ups.create!(household: vehicle.household, filled_on: Date.parse(on), odometer:, litres:, unit_price: price, fuel: vehicle.fuel,
                             discount_value: discount, discount_mode: mode, discount_kind: (kind if discount), full_tank: full, **rest)
  end

  def mock_car_fill_ups(car)
    [ fill(car, "2026-11-08", 41_463, 26.0, 30.5),
      fill(car, "2026-11-20", 41_795, 25.1, 30.5),
      fill(car, "2026-11-26", 41_990, 8.0, 30.3, discount: 10, mode: "total", kind: "Station app", full: false),
      fill(car, "2026-12-01", 42_180, 19.0, 30.3),
      fill(car, "2026-12-12", 42_566, 26.4, 30.1) ]
  end
end
