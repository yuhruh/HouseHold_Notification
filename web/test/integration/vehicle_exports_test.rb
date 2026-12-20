require "test_helper"

# Vehicles › Export…: the button on Fill-ups and Analysis, its sheet, and the CSV it downloads
class VehicleExportsTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.zone.local(2026, 12, 13, 12)
    @home = households(:home)
    @car = make_vehicle(@home)
    mock_car_fill_ups(@car)
    @scooter = make_vehicle(@home, kind: "scooter", start_odometer: 11_892)
    fill(@scooter, "2026-12-01", 12_000, 3.5, 29.2, discount: nil)
    fill(@scooter, "2025-03-01", 11_950, 3.0, 28.0, discount: nil)
  end

  def csv_rows = CSV.parse(response.body.delete_prefix(Vehicles::CsvExport::BOM))

  test "the CSV: an attachment named for the household and the dates, analysis then fill-ups" do
    sign_in_as users(:alex)
    get household_vehicle_export_path(@home, format: :csv)
    assert_response :success
    assert_equal "text/csv; charset=utf-8", response.media_type + "; charset=" + response.charset
    assert_match(/attachment/, response.headers["Content-Disposition"])
    assert_match(/我的家-vehicles-2026\.csv/, CGI.unescape(response.headers["Content-Disposition"]))
    assert response.body.start_with?(Vehicles::CsvExport::BOM)
    titles = csv_rows.map(&:first)
    assert_equal "分析 · 2026 · 2 輛車", titles.first
    assert_includes titles, "加油紀錄 · 6"
  end

  test "picked: one vehicle, last year, fill-ups only" do
    sign_in_as users(:alex)
    get household_vehicle_export_path(@home, format: :csv, vehicles: [ @scooter.id ], dates: "last_year", what: [ "fill_ups" ])
    rows = csv_rows
    assert_equal "加油紀錄 · 1", rows.first.first
    assert_equal [ "2025/03/01", "機車" ], rows[2].first(2)
    assert_match(/我的家-機車-2025\.csv/, CGI.unescape(response.headers["Content-Disposition"]))
  end

  test "a viewer can export too" do
    sign_in_as users(:google_only)
    get household_vehicle_export_path(@home, format: :csv)
    assert_response :success
  end

  test "another household's vehicle is never in the file; nonsense falls back to all, this year, both" do
    other = make_vehicle(households(:parents), nickname: "Theirs")
    fill(other, "2026-12-02", 41_500, 20.0, 30.0)
    sign_in_as users(:alex)
    get household_vehicle_export_path(@home, format: :csv, vehicles: [ other.id ], dates: "forever", what: [ "everything" ])
    body = response.body
    assert_no_match(/Theirs/, body)
    rows = csv_rows
    assert_equal "分析 · 2026 · 2 輛車", rows.first.first
    assert_includes rows.map(&:first), "加油紀錄 · 6"
  end

  test "its own page: the same choices, ticked as asked" do
    sign_in_as users(:alex)
    get household_vehicle_export_path(@home, vehicle: @car.id)
    assert_response :success
    assert_select "h1", text: "匯出"
    assert_select "form[action=?][method=get]", household_vehicle_export_path(@home, format: :csv) do
      assert_select "input[name='what[]'][checked]", 2
      assert_select "input[name='vehicles[]'][value=?][checked]", @car.id.to_s
      assert_select "input[name='vehicles[]'][value=?]:not([checked])", @scooter.id.to_s
      assert_select "input[name=dates][value=this_year][checked]"
      assert_select "label", text: "2025"
    end
  end

  test "Export… on Fill-ups and Analysis, with the sheet; not on Overview, nor without fill-ups" do
    sign_in_as users(:alex)
    get household_vehicles_path(@home, view: "fill_ups")
    assert_select "a[data-export-button][href=?]", household_vehicle_export_path(@home, what: [ "fill_ups" ], dates: "all"), text: "匯出這 7 筆 (CSV)…"
    assert_select "dialog[data-vehicle-export-sheet] form input[name='what[]']", 2
    assert_select "dialog[data-vehicle-export-sheet] form input[name='what[]'][value=fill_ups][checked]"
    assert_select "dialog[data-vehicle-export-sheet] form input[name='what[]'][value=analysis]:not([checked])"
    assert_select "dialog[data-vehicle-export-sheet] form input[name=dates][value=all][checked]"
    assert_select "[data-controller~=vehicle-export][data-vehicle-export-counts-value]"
    get household_vehicles_path(@home, view: "fill_ups", vehicle: @scooter.id)
    assert_select "a[data-export-button]", text: "匯出這 2 筆 (CSV)…"
    get household_vehicles_path(@home, view: "analysis", vehicle: @car.id)
    assert_select "a[data-export-button][href=?]", household_vehicle_export_path(@home, vehicle: @car.id), text: /\A\s*匯出…\s*\z/
    assert_select "dialog[data-vehicle-export-sheet] form input[name='what[]'][checked]", 2
    get household_vehicles_path(@home)
    assert_select "a[data-export-button]", 0
    assert_select "dialog[data-vehicle-export-sheet]", 0

    FillUp.delete_all
    get household_vehicles_path(@home, view: "fill_ups")
    assert_select "a[data-export-button]", 0
  end

  test "Fill-ups: Import old fill-ups beside Export, as Import CSV is in Bills; owners only" do
    sign_in_as users(:alex)
    get household_vehicles_path(@home, view: "fill_ups")
    assert_select "a[data-import-old-fill-ups][href=?]", new_household_fill_up_import_path(@home), text: "匯入舊加油紀錄"
    sign_in_as users(:google_only)
    get household_vehicles_path(@home, view: "fill_ups")
    assert_select "a[data-export-button]"
    assert_select "a[data-import-old-fill-ups]", 0
  end
end
