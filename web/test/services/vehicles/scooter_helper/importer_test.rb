require "test_helper"

class Vehicles::ScooterHelper::ImporterTest < ActiveSupport::TestCase
  Importer = Vehicles::ScooterHelper::Importer

  setup do
    @home = households(:home)
    @alex = users(:alex)
    travel_to Time.zone.local(2026, 12, 12, 12)
    @car = make_vehicle(@home, brand: "Toyota", model: "Corolla", plate: "ABC-1234", start_odometer: 0)
  end

  test "imports every fill-up with what was paid kept, the old scooter as sold, and km/L from full tank to full tank" do
    import = read_backup(@home, @alex)
    result = Importer.call(import, user: @alex)
    assert_equal 31, result.imported

    expected = backup_fill_ups.select { it[5] == "Blue" }.map(&:first)
    assert_equal expected, @car.fill_ups.order(:filled_on).pluck(:paid).map(&:to_i)
    assert_equal 3, @car.fill_ups.where(full_tank: false).count
    assert_equal 60_390, @car.reload.start_odometer
    assert_equal [ @alex.id ], @car.fill_ups.distinct.pluck(:filled_by_id)

    old = @home.vehicles.find_by!(nickname: "舊機車")
    assert old.archived?
    assert_equal [ "scooter", "XYZ-987", 1999, 52_400 ], [ old.kind, old.plate, old.year, old.start_odometer ]

    # After a top-up (200 km on 8 L), the next full tank counts both: 390 km on 30 L
    tanks = Vehicles::Tanks.new(@car)
    after = @car.fill_ups.order(:odometer).to_a[8]
    assert_in_delta 390.0 / 30, tanks.tank(after).km_per_litre.to_f, 0.01
  end

  test "the discount's name goes on fill-ups with a discount" do
    import = read_backup(@home, @alex)
    import.update!(choices: { "discount_kind" => "Credit card" })
    Importer.call(import, user: @alex)
    assert_equal [ "Credit card" ], @car.fill_ups.distinct.pluck(:discount_kind)
  end

  test "importing the same file again adds nothing" do
    Importer.call(read_backup(@home, @alex), user: @alex)
    again = Vehicles::ScooterHelper::Planner.new(read_backup(@home, @alex))
    assert again.nothing_new?
    assert_no_difference -> { FillUp.count } do
      Importer.call(read_backup(@home, @alex), user: @alex)
    end
  end

  test "a near one taken from the file replaces the one logged here, and Undo puts it back" do
    mine = fill(@car, "2025-01-25", 60_778, 29.0, 30.3)
    import = read_backup(@home, @alex)
    import.update!(choices: { "near" => { "2" => "file" } })
    Importer.call(import, user: @alex)
    assert_equal BigDecimal("30.5"), mine.reload.litres
    assert_nil mine.fill_up_import_id

    import.reload.undo!
    assert_equal BigDecimal("29"), mine.reload.litres
  end

  test "Undo takes the fill-ups and added vehicles back and the starting odometer, until one is edited" do
    import = read_backup(@home, @alex)
    Importer.call(import, user: @alex)
    assert import.reload.undoable?

    import.undo!
    assert_equal 0, @car.fill_ups.count
    assert_equal 0, @car.reload.start_odometer
    assert_nil @home.vehicles.find_by(nickname: "舊機車")
    assert import.reload.undone?

    second = read_backup(@home, @alex)
    Importer.call(second, user: @alex)
    travel 1.minute
    @car.fill_ups.first.update!(station: "Somewhere else")
    assert second.reload.edited_since?
    assert_not second.undoable?
  end

  test "only the latest import can be undone" do
    first = read_backup(@home, @alex, scooter_helper_backup(backup_fill_ups.first(10)))
    Importer.call(first, user: @alex)
    travel 1.minute
    Importer.call(read_backup(@home, @alex), user: @alex)
    assert_not first.reload.undoable?
  end
end
