require "test_helper"

class Vehicles::ScooterHelper::PlannerTest < ActiveSupport::TestCase
  Planner = Vehicles::ScooterHelper::Planner

  setup do
    @home = households(:home)
    @alex = users(:alex)
    travel_to Time.zone.local(2026, 12, 12, 12)
  end

  def plan(import = read_backup(@home, @alex)) = Planner.new(import)

  test "a plate matches with or without the dash; an old vehicle nobody has is added as sold" do
    car = make_vehicle(@home, brand: "Toyota", model: "Corolla", plate: "abc1234")
    plan = plan()
    blue, old = plan.vehicles
    assert_equal car, blue.match
    assert_equal "v#{car.id}", blue.target
    assert_nil old.match
    assert_equal "sold", old.target
  end

  test "with no match, a vehicle filled up lately is new" do
    blue, = plan.vehicles
    assert_equal "new", blue.target
  end

  test "top-ups are guessed at 1.25× the median km per litre; the rest are full tanks" do
    plan = plan()
    blue_rows = plan.rows.select { it.old_vehicle.key == "Blue" }
    assert_equal ScooterHelperFile::TOP_UPS, blue_rows.each_index.select { blue_rows[it].guessed_top_up }
    assert_equal 3, plan.top_ups.size
    assert blue_rows.reject(&:guessed_top_up).all?(&:full_tank)
    assert_in_delta 25.0, blue_rows[7].ratio.to_f, 0.01

    # One fill-up alone (the old scooter) is never guessed
    assert_not plan.rows.find { it.old_vehicle.key == "舊機車" }.guessed_top_up
  end

  test "a top-up switched off is a full tank" do
    import = read_backup(@home, @alex)
    id = plan(import).top_ups.first.id
    import.update!(choices: { "top_up" => { id.to_s => "0" } })
    row = plan(import).rows.find { it.id == id }
    assert row.guessed_top_up
    assert row.full_tank
  end

  test "what was paid is kept: a coupon becomes a discount on the total" do
    rows = plan.rows.select { it.old_vehicle.key == "Blue" }
    coupon = rows[ScooterHelperFile::COUPON]
    assert_equal [ coupon ], plan.mismatches
    assert_equal "total", coupon.discount_mode
    assert_equal coupon.pump_total - coupon.paid, coupon.discount_value
    assert_equal 25, coupon.expected - coupon.paid

    plain = rows.first
    assert_equal [ "per_litre", BigDecimal("1") ], [ plain.discount_mode, plain.discount_value ]
  end

  test "already here is skipped; same day with nearly the same odometer asks" do
    car = make_vehicle(@home, brand: "Toyota", model: "Corolla", plate: "ABC-1234")
    fill(car, "2025-01-04", 60_390, 30.0, 30.5)
    fill(car, "2025-01-25", 60_778, 29.0, 30.3)
    plan = plan()
    assert_equal [ 1 ], plan.repeats.map(&:id)
    near = plan.nears.sole
    assert_equal 2, near.id
    assert_equal "keep", near.choice
    assert_not near.imported?
    assert_equal 28, plan.to_import.count { it.old_vehicle.key == "Blue" }
  end

  test "an odometer lower than an earlier day's is out of order, imported unless skipped" do
    rows = backup_fill_ups
    rows[10][1] = 61_000.0
    import = read_backup(@home, @alex, scooter_helper_backup(rows))
    back = plan(import).backwards.sole
    assert back.imported?
    import.update!(choices: { "backwards" => { back.id.to_s => "skip" } })
    assert_not plan(import).backwards.sole.imported?
  end

  test "a date after today is skipped" do
    rows = backup_fill_ups + [ [ 900, 80_000.0, 30.0, "95", "2027-01-05", "Blue", "", 30.0, 0.0 ] ]
    assert_equal 1, plan(read_backup(@home, @alex, scooter_helper_backup(rows))).future.size
  end

  test "the starting odometer moves to the first imported reading" do
    car = make_vehicle(@home, brand: "Toyota", model: "Corolla", plate: "ABC-1234", start_odometer: 0)
    assert_equal [ [ car, 0, 60_390 ] ], plan.start_changes
  end

  test "skipping a vehicle skips its fill-ups" do
    import = read_backup(@home, @alex)
    import.update!(choices: { "vehicles" => { "舊機車" => "skip" } })
    plan = plan(import)
    assert_equal 1, plan.skipped_vehicle.size
    assert_equal 30, plan.to_import.size
  end
end
