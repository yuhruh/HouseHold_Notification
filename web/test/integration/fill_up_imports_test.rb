require "test_helper"

# Vehicles › Import old fill-ups from a Scooter Helper backup (a made-up one, test/test_helpers)
class FillUpImportsTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    travel_to Time.zone.local(2026, 12, 12, 12)
    @car = make_vehicle(@home, brand: "Toyota", model: "Corolla", plate: "ABC-1234", start_odometer: 0)
  end

  test "Overview offers the import until the first fill-up (then it's on Fill-ups); it says where the file is" do
    sign_in_as users(:alex)
    get household_vehicles_path(@home)
    assert_select "a[data-import-old-fill-ups][href=?]", new_household_fill_up_import_path(@home), text: /匯入舊加油紀錄/
    fill(@car, "2026-12-01", 500, 30.0, 31.9)
    get household_vehicles_path(@home)
    assert_select "a[data-import-old-fill-ups]", 0
    get household_vehicles_path(@home, view: "fill_ups")
    assert_select "a[data-import-old-fill-ups][href=?]", new_household_fill_up_import_path(@home)
    get new_household_fill_up_import_path(@home)
    assert_response :success
    assert_select "[data-fill-up-import-new]", text: /檔案在哪裡.*備份.*下載.*寄給自己/m
    assert_select "input[type=file][name=file]"
  end

  test "upload → 1 Vehicles → 2 Check → Import → Fill-ups with the ✓ line → Undo" do
    sign_in_as users(:alex)
    patch locale_path, params: { locale: "en" }
    post household_fill_up_imports_path(@home), params: { file: backup_upload }
    import = @home.fill_up_imports.sole
    assert_redirected_to household_fill_up_import_path(@home, import)
    assert_equal 31, import.rows.size

    follow_redirect!
    assert_select "[aria-current=step]", text: /Vehicles/
    assert_select "[data-old-vehicle='Blue']", text: /Same plate/ do
      assert_select "input[name='choices[vehicles][Blue]'][value='v#{@car.id}'][checked]"
    end
    assert_select "[data-old-vehicle='舊機車']", text: /Not one of yours.*added as sold/m do
      assert_select "input[name='choices[vehicles][舊機車]'][value=sold][checked]"
    end
    assert_select "p", text: /3 service records aren't imported yet/

    patch household_fill_up_import_path(@home, import), params: { choices: { vehicles: { "Blue" => "v#{@car.id}", "舊機車" => "sold" } } }
    assert_redirected_to household_fill_up_import_path(@home, import, step: "check")
    follow_redirect!
    assert_select "[data-import-counts]", text: /In the file\s*31.*Already here\s*0.*Need a look\s*4.*Fine\s*27/m
    assert_select "[data-import-top-ups]", text: /3 look like top-ups/
    assert_select "[data-import-amounts]", text: /1 amount isn't price × litres/
    assert_select "[data-import-discount] input[name='choices[discount_kind]']"
    assert_select "[data-import-vehicle-changes]", text: /Car: starting odometer 0 → 60,390 km.*Adds 舊機車 as sold/m
    assert_select "[data-import-ready] button", text: "Import 31 fill-ups"

    top_up = import.rows.select { it["vehicle"] == "Blue" }[7]["id"]
    post commit_household_fill_up_import_path(@home, import), params: { choices: { discount_kind: "Card", top_up: { top_up.to_s => "0" } } }
    assert_redirected_to household_vehicles_path(@home, view: "fill_ups", imported: import.id)
    assert_equal 30, @car.fill_ups.count
    assert_equal 2, @car.fill_ups.where(full_tank: false).count
    assert_equal [ "Card" ], @car.fill_ups.distinct.pluck(:discount_kind)

    follow_redirect!
    assert_select "[data-imported-line]", text: /Imported 31 fill-ups.*See the 2 top-ups/m
    # A year a page, and every month open, so the imported ones can be checked
    assert_select "[data-fill-up-pages]", minimum: 1
    assert_select "details[data-month][open]", minimum: 1
    assert_select "details[data-month]:not([open])", count: 0

    # An imported top-up says why it was marked one
    get edit_household_fill_up_path(@home, @car.fill_ups.where(full_tank: false).order(:odometer).first)
    assert_select "[data-imported-note]", text: /Imported from Scooter Helper.*\+200 km on 8.0 L would be 25.0 km\/L/m

    post undo_household_fill_up_import_path(@home, import)
    assert_redirected_to household_vehicles_path(@home, view: "fill_ups")
    assert_equal 0, @car.fill_ups.count
    assert_nil @home.vehicles.find_by(nickname: "舊機車")
  end

  test "the same file again: nothing new, and no Import button" do
    sign_in_as users(:alex)
    post household_fill_up_imports_path(@home), params: { file: backup_upload }
    post commit_household_fill_up_import_path(@home, @home.fill_up_imports.sole)
    post household_fill_up_imports_path(@home), params: { file: backup_upload }
    get household_fill_up_import_path(@home, @home.fill_up_imports.pending.sole, step: "check")
    assert_select "[data-nothing-new]", text: /沒有新的紀錄.*31 筆/m
    assert_select "[data-import-ready]", count: 0
  end

  test "a file that isn't a backup says so and saves nothing" do
    sign_in_as users(:alex)
    pdf = Tempfile.new("bill").tap { it.write("%PDF-1.4 a bill"); it.flush }
    assert_no_difference -> { FillUpImport.count } do
      post household_fill_up_imports_path(@home), params: { file: backup_upload(pdf.path, name: "bill.pdf") }
    end
    assert_response :unprocessable_content
    assert_select "[data-fill-up-import-failed]", text: /這不是機車小幫手的備份檔.*沒有存任何東西/m
  end

  test "an expired preview starts over" do
    sign_in_as users(:alex)
    post household_fill_up_imports_path(@home), params: { file: backup_upload }
    import = @home.fill_up_imports.sole
    travel 2.hours
    get household_fill_up_import_path(@home, import)
    assert_redirected_to new_household_fill_up_import_path(@home)
  end

  test "another household's import can't be opened or undone" do
    other = households(:parents)
    import = read_backup(other, users(:google_only))
    sign_in_as users(:alex)
    get household_fill_up_import_path(@home, import)
    assert_redirected_to new_household_fill_up_import_path(@home)
    post undo_household_fill_up_import_path(@home, import)
    assert_response :not_found
  end

  test "a viewer can't import" do
    sign_in_as users(:google_only)
    get new_household_fill_up_import_path(@home)
    assert_response :forbidden
    assert_no_difference -> { FillUpImport.count } do
      post household_fill_up_imports_path(@home), params: { file: backup_upload }
    end
  end
end
