require "test_helper"

class Vehicles::ScooterHelper::ReaderTest < ActiveSupport::TestCase
  Reader = Vehicles::ScooterHelper::Reader

  def unreadable(path)
    error = assert_raises(Reader::Unreadable) { Reader.call(path) }
    error.reason
  end

  test "reads vehicles and fill-ups: liter is the price, volume the litres, dollar what was paid" do
    result = Reader.call(scooter_helper_backup)
    assert_equal 31, result.rows.size
    assert_equal 3, result.service_count
    assert_equal 0, result.dropped

    car, scooter = result.vehicles
    assert_equal({ "key" => "Blue", "name" => "Blue", "brand" => "Toyota", "plate" => "ABC-1234", "year" => 2018, "kind" => "car", "fuel" => "95", "station" => "中油" }, car)
    assert_equal [ "scooter", 1999, "92" ], scooter.values_at("kind", "year", "fuel")

    first = result.rows.find { it["vehicle"] == "Blue" }
    assert_equal({ "id" => 1, "vehicle" => "Blue", "date" => "2025-01-04", "odometer" => 60_390, "litres" => "30.0", "price" => "30.5",
                   "discount" => "1.0", "paid" => 885, "fuel" => "95", "station" => "中油" }, first)
  end

  test "float noise is rounded to 2 decimals, and (台塑) sets the station" do
    rows = Reader.call(scooter_helper_backup).rows.select { it["vehicle"] == "Blue" }
    assert_equal "30.53", rows[ScooterHelperFile::NOISY]["litres"]
    assert_equal [ "95", "台塑" ], rows[ScooterHelperFile::FPCC].values_at("fuel", "station")
    assert_equal [ "中油" ], (rows - [ rows[ScooterHelperFile::FPCC] ]).map { it["station"] }.uniq
  end

  test "a fill-up with no date or no litres is dropped, and counted" do
    path = scooter_helper_backup(backup_fill_ups + [ [ 100, 99_000.0, 30.0, "95", "", "Blue", "", 3.0, 0.0 ], [ 100, 99_100.0, 30.0, "95", "2026-01-01", "Blue", "", 0.0, 0.0 ] ])
    result = Reader.call(path)
    assert_equal 31, result.rows.size
    assert_equal 2, result.dropped
  end

  test "a fill-up for a vehicle not in scooter_table still gets one" do
    result = Reader.call(scooter_helper_backup(backup_fill_ups + [ [ 100, 1_000.0, 30.0, "98無鉛汽油", "2026-01-01", "Ghost", "", 3.3, 0.0 ] ]))
    assert_equal({ "key" => "Ghost", "name" => "Ghost", "kind" => "scooter", "fuel" => "98" }, result.vehicles.last.slice("key", "name", "kind", "fuel"))
  end

  test "refuses what isn't a Scooter Helper backup" do
    pdf = Tempfile.new("x").tap { it.write("%PDF-1.4 hello"); it.flush }
    assert_equal :not_sqlite, unreadable(pdf.path)

    empty = Tempfile.new("e")
    db = SQLite3::Database.new(empty.path)
    db.execute("CREATE TABLE fuel_table(_id INTEGER)")
    db.close
    assert_equal :not_backup, unreadable(empty.path)

    assert_equal :no_fill_ups, unreadable(scooter_helper_backup([]))
  end

  test "a view named like a table is never read" do
    path = scooter_helper_backup(sql: "ALTER TABLE fuel_table RENAME TO real_fuel; CREATE VIEW fuel_table AS SELECT * FROM real_fuel;")
    assert_equal :not_backup, unreadable(path)
  end

  test "missing columns and big files are refused" do
    path = scooter_helper_backup(sql: "ALTER TABLE fuel_table DROP COLUMN volume;")
    assert_equal :not_backup, unreadable(path)

    big = Tempfile.new("big").tap { it.write("SQLite format 3\0"); it.write("0" * (Reader::MAX_BYTES + 1)); it.flush }
    assert_equal :too_large, unreadable(big.path)
  end
end
