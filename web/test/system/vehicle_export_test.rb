require "test_helper"

# Vehicles › Export…: the sheet's line follows the ticks, Download turns off with nothing to download,
# and Download closes the sheet (the CSV itself: test/integration/vehicle_exports_test.rb). Signs in,
# then sets the server's clock to Dec 20, 2026 (sign_in), so "This year" holds the sample fill-ups
class VehicleExportTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["VEHICLE_EXPORT_SHOTS"]

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
    # The sample fill-ups are in Nov and Dec 2026: "This year" is 2026 on the server's clock. Set after
    # signing in, so the login cookie keeps the real clock's expiry
    travel_to Time.zone.local(2026, 12, 20, 12)
  end

  test "phone: tick and untick, the line says what you'll get; Download closes the sheet" do
    home = households(:home)
    car = make_vehicle(home, nickname: "Family car")
    mock_car_fill_ups(car)
    blue = make_vehicle(home, kind: "scooter", nickname: "Blue scooter", start_odometer: 11_892)
    fill(blue, "2026-12-01", 12_000, 3.5, 29.2, discount: nil)
    yellow = make_vehicle(home, kind: "scooter", nickname: "Yellow scooter", start_odometer: 15_500)
    fill(yellow, "2026-11-18", 15_744, 3.8, 29.4, discount: nil)
    fill(yellow, "#{Date.current.year - 1}-06-01", 15_600, 3.0, 28.0, discount: nil)
    all = home.fill_ups.count
    sign_in

    visit household_vehicles_path(home, view: "fill_ups", locale: "en")
    shot "1-fill-ups"
    find("a[data-export-button]", text: "Export These #{all} (CSV)…").click
    sheet = find("dialog[data-vehicle-export-sheet][open]")
    line = sheet.find("[data-vehicle-export-target=line]")
    assert_equal "#{all} fill-ups · 3 vehicles · all dates · CSV", line.text
    shot "2-sheet"

    sheet.find("label[data-export-part=analysis]").click
    assert_equal "Analysis + #{all} fill-ups · 3 vehicles · all dates · CSV", line.text
    sheet.find("label[data-export-part=fill_ups]").click
    assert_equal "Analysis · 3 vehicles · all dates · CSV", line.text
    sheet.find("label[data-export-part=analysis]").click
    assert_equal "Tick Fill-ups or Analysis", line.text
    assert sheet.find("button[type=submit]").disabled?
    shot "3-nothing-ticked"

    sheet.find("label[data-export-part=fill_ups]").click
    sheet.find("label", text: "Blue scooter").click
    sheet.find("label", text: "Yellow scooter").click
    sheet.find("label", text: "This year").click
    assert_equal "#{home.fill_ups.where(vehicle: car, filled_on: Date.current.beginning_of_year..).count} fill-ups · Family car · #{Date.current.year} · CSV", line.text
    sheet.find("label", text: "Yellow scooter").click
    sheet.find("label", text: "All").click
    assert_equal "#{car.fill_ups.count + yellow.fill_ups.count} fill-ups · 2 vehicles · all dates · CSV", line.text
    assert_not sheet.find("button[type=submit]").disabled?
    shot "4-two-vehicles-all-dates"

    sheet.find("button[type=submit]").click
    assert_no_selector "dialog[data-vehicle-export-sheet][open]", wait: 5
    assert_current_path household_vehicles_path(home, view: "fill_ups", locale: "en")
  end

  test "computer: Export… on Analysis opens the same sheet as a dialog" do
    page.driver.browser.manage.window.resize_to(1280, 900)
    home = households(:home)
    car = make_vehicle(home)
    mock_car_fill_ups(car)
    sign_in
    visit household_vehicles_path(home, view: "analysis", locale: "en")
    find("a[data-export-button]").click
    assert_selector "dialog[data-vehicle-export-sheet][open] [data-vehicle-export-target=line]", text: /fill-ups · Car · #{Date.current.year} · CSV/
    shot "5-computer"
    find("dialog[open] button[aria-label=Close]").click
    assert_no_selector "dialog[data-vehicle-export-sheet][open]"
  end
end
