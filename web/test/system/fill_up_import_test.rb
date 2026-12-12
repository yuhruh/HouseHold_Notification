require "test_helper"

# Import old fill-ups on a phone: Overview's button → where the file is → choose it → 1 Vehicles → 2 Check
# (open the top-ups, untick one, name the discount) → Import → Fill-ups with the ✓ line (a made-up backup)
class FillUpImportTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["IMPORT_SHOTS"]

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  test "phone: choose the backup, check, import, and see the ✓ line" do
    home = households(:home)
    users(:alex).update!(locale: "en")
    car = make_vehicle(home, brand: "Toyota", model: "Corolla", plate: "ABC-1234", start_odometer: 0)
    path = scooter_helper_backup

    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10

    visit household_vehicles_path(home)
    shot "1-overview"
    find("a[data-import-old-fill-ups]").click
    assert_text "Where the file is"
    attach_file "file", path
    shot "2-choose"
    click_button "Choose backup file"

    assert_selector "[data-old-vehicle='Blue']", text: "Same plate"
    shot "3-vehicles"
    click_button "Next: check ›"

    assert_selector "[data-import-counts]", text: /In the file\s*31/
    within("[data-import-top-ups]") { all("input[type=checkbox]").last.uncheck }
    fill_in "choices_discount_kind", with: "Card"
    shot "4-check"
    click_button "Import 31 fill-ups"

    assert_selector "[data-imported-line]", text: "Imported 31 fill-ups"
    assert_selector "[data-imported-line]", text: "See the 2 top-ups"
    shot "5-imported"
    assert_equal 2, car.fill_ups.where(full_tank: false).count
    assert_equal [ "Card" ], car.fill_ups.distinct.pluck(:discount_kind)
  end
end
