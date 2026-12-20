require "test_helper"

class BackLinkTest < ActionDispatch::IntegrationTest
  setup { sign_in_as users(:alex) }

  # A plain link (no browser-history script), so it never steps back into a form already sent
  test "signed-in pages have a Back to Dashboard link to the household home" do
    home = households(:home)
    [ household_records_path(home), household_settings_path(home), account_path ].each do |path|
      get path
      assert_select "a[href=?]:not([data-controller])", household_path(home), { count: 1, text: "‹ 回到首頁" }, path
    end
  end

  test "Records opened from Past Records → See All lead back to that record, through filtering and paging" do
    home = households(:home)
    Categories::Seed.call(home)
    record = home.records.create!(record_type: "expense", category: home.categories.find_by!(name_zh: "水費"), period: Period.parse(2026, "1月-2月"))
    get household_records_path(home, category_id: record.category_id, from: record.id)
    assert_select "a[href=?]", household_record_path(home, record), text: "‹ 回到上一頁"
    assert_select "input[type=hidden][name=from][value=?]", record.id.to_s
    get household_records_path(home, from: 0)
    assert_select "a[href=?]", household_path(home), text: "‹ 回到首頁"
  end

  test "Supplies pages lead back to the Supplies list; the list itself back to the household home" do
    home = households(:home)
    supply = home.supplies.create!(name: "Toilet paper", unit: "roll", level: 4, level_at: Time.current)
    [ household_supply_path(home, supply), edit_household_supply_path(home, supply), new_household_supply_path(home),
      scan_household_supplies_path(home), restock_household_supplies_path(home) ].each do |path|
      get path
      assert_select "a[href=?]", household_supplies_path(home), { text: "‹ 回到日用品" }, path
      assert_select "a", { text: "‹ 回到首頁", count: 0 }, path
    end
    get household_supplies_path(home)
    assert_select "a[href=?]", household_path(home), text: "‹ 回到首頁"
  end

  test "Vehicles' Fill-ups, Analysis and the pages they open lead back to Vehicles; Overview to the household home" do
    home = households(:home)
    car = make_vehicle(home)
    fill_up = fill(car, "2026-12-01", 41_500, 30.0, 31.9)
    [ household_vehicles_path(home, view: "fill_ups"), household_vehicles_path(home, view: "analysis"),
      new_household_fill_up_path(home), edit_household_fill_up_path(home, fill_up), new_household_fill_up_import_path(home),
      household_vehicle_export_path(home), new_household_vehicle_path(home), edit_household_vehicle_path(home, car) ].each do |path|
      get path
      assert_select "a[href=?]", household_vehicles_path(home), { text: "‹ 回到車輛" }, path
      assert_select "a", { text: "‹ 回到首頁", count: 0 }, path
    end
    get household_vehicles_path(home, view: "fill_ups", vehicle: car.id)
    assert_select "a[href=?]", household_vehicles_path(home, vehicle: car.id), text: "‹ 回到車輛"
    # A form sent back with a mistake: vehicle is the form there, not a vehicle to keep
    post household_vehicles_path(home), params: { vehicle: { kind: "car", fuel: "95" } }
    assert_response :unprocessable_content
    assert_select "a[href=?]", household_vehicles_path(home), text: "‹ 回到車輛"
    get household_vehicles_path(home)
    assert_select "a[href=?]", household_path(home), text: "‹ 回到首頁"
  end

  test "the household home itself has none" do
    get household_path(households(:home))
    assert_select "a", text: "‹ 回到首頁", count: 0
  end
end
