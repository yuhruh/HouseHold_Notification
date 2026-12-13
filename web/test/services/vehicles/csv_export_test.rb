require "test_helper"

class Vehicles::CsvExportTest < ActiveSupport::TestCase
  setup do
    travel_to Time.zone.parse("2026-12-13 10:00")
    I18n.locale = :en
    @home = households(:home)
    @car = make_vehicle(@home, nickname: "Family car")
    mock_car_fill_ups(@car)
    @blue = make_vehicle(@home, kind: "scooter", nickname: "Blue scooter", start_odometer: 11_892)
    fill(@blue, "2026-12-01", 12_000, 3.5, 29.2, discount: nil)
    fill(@blue, "2026-12-10", 12_304, 3.6, 29.0, discount: nil)
    @yellow = make_vehicle(@home, kind: "scooter", nickname: "Yellow scooter", start_odometer: 5_000)
    fill(@yellow, "2025-06-01", 5_100, 3.0, 28.0, discount: nil)
    fill(@yellow, "2026-11-18", 15_744, 3.8, 29.4, discount: nil, station: "=cmd")
    @all = Vehicle.name_all([ @car, @blue, @yellow ])
    @year = Date.new(2026).beginning_of_year..Date.new(2026, 12, 13)
  end

  teardown { I18n.locale = I18n.default_locale }

  def rows(**options)
    csv = Vehicles::CsvExport.new(@home, vehicles: @all, range: @year, **options).to_csv
    assert csv.start_with?(Vehicles::CsvExport::BOM)
    CSV.parse(csv.delete_prefix(Vehicles::CsvExport::BOM))
  end

  # The rows under a section's title, up to the blank row after it
  def section(rows, title)
    start = rows.index { it.first.to_s.start_with?(title) }
    assert start, "no #{title} section"
    rows[(start + 1)..].take_while { it.any?(&:present?) }
  end

  test "analysis first, then the fill-ups, oldest first, with a Vehicle column" do
    all = rows
    titles = all.map(&:first).compact
    assert_equal "Analysis · 2026 · 3 vehicles", titles.first
    %w[Totals\ per\ vehicle Spend\ per\ month km/L\ per\ full\ tank Discounts\ by\ kind Price\ per\ litre Fill-ups\ ·\ 8].each_cons(2) do |a, b|
      assert_operator titles.index(a), :<, titles.index(b), "#{a} before #{b}"
    end
    fill_ups = section(all, "Fill-ups · 8")
    assert_equal %w[Date Vehicle Odometer\ (km) Driven\ (km) Fuel Litres Full\ tank km/L Price/L Discount Discount\ kind Paid Station Filled\ by], fill_ups.first
    dates = fill_ups.drop(1).map(&:first)
    assert_equal dates.sort, dates
    assert_equal [ "2026/11/08", "Family car", "41463", "463", "95", "26", "Yes", nil, "30.5", "26", "Credit card", "767", nil, nil ], fill_ups[1]
  end

  test "a top-up says No with no km/L; a measured tank has its km/L; Driven is per vehicle" do
    fill_ups = section(rows(analysis: false), "Fill-ups")
    top_up = fill_ups.find { it[0] == "2026/11/26" }
    assert_equal [ "Family car", "195", "No", nil ], top_up.values_at(1, 3, 6, 7)
    dec01 = fill_ups.find { it[0] == "2026/12/01" && it[1] == "Family car" }
    assert_equal "14.3", dec01[7] # 385 km over the top-up's 8 L and its own 19 L
    blue = fill_ups.select { it[1] == "Blue scooter" }
    assert_equal [ "108", "304" ], blue.map { it[3] }
    yellow = fill_ups.find { it[1] == "Yellow scooter" }
    assert_equal "10644", yellow[3], "from its 2025 fill-up, before the dates"
  end

  test "totals per vehicle, then All; spend per month a column per vehicle" do
    all = rows
    totals = section(all, "Totals per vehicle")
    assert_equal [ "Vehicle", "Fill-ups", "Driven (km)", "Litres", "km/L", "Spent", "Cost per km", "Saved" ], totals.first
    car = totals.find { it[0] == "Family car" }
    assert_equal [ "5", "1566", "104.5", "14.1", "3066" ], car.values_at(1, 2, 3, 4, 5)
    assert_equal "All", totals.last[0]
    assert_equal (3066 + 102 + 104 + 112).to_s, totals.last[5]
    spend = section(all, "Spend per month")
    assert_equal [ "Month", "Family car", "Blue scooter", "Yellow scooter", "All" ], spend.first
    assert_equal [ "2026/11", "1740", "0", "112", "1852" ], spend[1]
    assert_equal [ "2026/12", "1326", "206", "0", "1532" ], spend[2]
    assert_equal 3, spend.size, "months without fill-ups are left out"
  end

  test "one vehicle: no All row or column, its name in the title and the file name" do
    export = Vehicles::CsvExport.new(@home, vehicles: [ @car ], range: @year)
    all = CSV.parse(export.to_csv.delete_prefix(Vehicles::CsvExport::BOM))
    assert_equal "Analysis · 2026 · Family car", all.first.first
    assert_not section(all, "Totals per vehicle").any? { it[0] == "All" }
    assert_equal [ "Month", "Family car" ], section(all, "Spend per month").first
    assert_equal "#{@home.name}-Family car-2026.csv", export.filename
  end

  test "only analysis, or only fill-ups" do
    assert_not rows(fill_ups: false).any? { it.first.to_s.start_with?("Fill-ups") }
    assert_not rows(analysis: false).any? { it.first.to_s.start_with?("Analysis") }
  end

  test "the dates limit both parts; a sold vehicle not used in them is left out" do
    @yellow.update!(archived_at: Time.current)
    export = Vehicles::CsvExport.new(@home, vehicles: @all, range: Date.new(2026, 12, 1)..Date.new(2026, 12, 13), dates: "last_12")
    all = CSV.parse(export.to_csv.delete_prefix(Vehicles::CsvExport::BOM))
    assert_equal [ "Family car", "Blue scooter", "All" ], section(all, "Totals per vehicle").drop(1).map(&:first)
    assert section(all, "Fill-ups").drop(1).all? { it[0] >= "2026/12/01" }
    assert_equal "#{@home.name}-vehicles-last-12-months-2026-12-13.csv", export.filename
  end

  test "discounts by kind and price per litre" do
    all = rows
    assert_equal [ [ "Kind", "Saved", "Fill-ups" ], [ "Credit card", "96", "4" ], [ "Station app", "10", "1" ] ], section(all, "Discounts by kind")
    prices = section(all, "Price per litre")
    assert_equal [ "Month", "Fuel", "Pump", "You paid" ], prices.first
    assert_includes prices, [ "2026/12", "92", "29.1", "29.0" ]
  end

  test "a cell that would run as a formula gets a quote" do
    yellow = section(rows(analysis: false), "Fill-ups").find { it[1] == "Yellow scooter" }
    assert_equal "'=cmd", yellow[12]
  end

  test "headings in 中文" do
    I18n.locale = :"zh-TW"
    all = rows
    assert_equal "分析 · 2026 · 3 輛車", all.first.first
    assert_equal [ "日期", "車輛", "里程（km）" ], section(all, "加油紀錄").first.first(3)
    assert_includes all.map(&:first), "每月油費"
  end
end
