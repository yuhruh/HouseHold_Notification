require "test_helper"

# Add a vehicle: tapping a color redraws the Car button and the preview at once (vehicle_color_controller)
class VehicleColorTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["VEHICLE_SHOTS"]

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  test "phone: Red turns the Car button and the preview red; Scooter takes it, None goes back" do
    home = households(:home)
    sign_in
    visit new_household_vehicle_path(home)
    fill_in "Model", with: "Altis"
    find("label", exact_text: "Red").click
    assert_selector "[data-vehicle-color-target=name]", text: "Red Altis"
    assert_selector "[data-vehicle-color-target=preview][src*='vehicles/hatchback_red']"
    assert_selector "[data-vehicle-color-target=picture][data-kind=car][src*='vehicles/hatchback_red']"
    assert_selector "[data-vehicle-color-target=picture][data-kind=scooter][src*='icons/scooter']"

    find("label", text: "Scooter").click
    assert_selector "[data-vehicle-color-target=preview][src*='vehicles/scooter_red']"
    assert_selector "[data-vehicle-color-target=picture][data-kind=car][src*='icons/hatchback']"

    find("label", text: /None\z/).click
    assert_selector "[data-vehicle-color-target=name]", text: /\AAltis\z/
    assert_selector "[data-vehicle-color-target=preview][src*='icons/scooter']"
  end

  test "phone: Sedan then Red; Hatchback keeps the red, Blue keeps the hatchback; Scooter hides Body style" do
    home = households(:home)
    sign_in
    visit new_household_vehicle_path(home)
    fill_in "Model", with: "Altis"
    find("[data-body-style=sedan]").click
    assert_selector "[data-vehicle-color-target=preview][src*='icons/sedan']"
    find("label", exact_text: "Red").click
    assert_selector "[data-vehicle-color-target=preview][src*='vehicles/sedan_red']"
    assert_selector "[data-vehicle-color-target=stylePicture][data-style=hatchback][src*='vehicles/hatchback_red']"
    shot "1-sedan-red"

    find("[data-body-style=hatchback]").click
    assert_selector "[data-vehicle-color-target=preview][src*='vehicles/hatchback_red']"
    find("label", exact_text: "Blue").click
    assert_selector "[data-vehicle-color-target=preview][src*='vehicles/hatchback_blue']"
    assert_selector "input[name='vehicle[body_style]'][value=hatchback]:checked", visible: :all

    find("label", text: "Scooter").click
    assert_no_selector "[data-vehicle-color-target=styles]"
    assert_selector "[data-vehicle-color-target=preview][src*='vehicles/scooter_blue']"
    find("label", text: /Car\z/).click
    assert_selector "[data-vehicle-color-target=styles]"

    find("[data-body-style=sedan]").click
    fill_in "Odometer now", with: "41000"
    find("button[type=submit]").click
    assert_selector "[data-vehicle-card] img[src*='vehicles/sedan_blue']"
    shot "2-vehicles"
  end

  test "phone: five body styles in one row you swipe; SUV then Red, RV keeps the red; Edit opens at the RV" do
    home = households(:home)
    sign_in
    visit new_household_vehicle_path(home)
    assert_selector "[data-body-style]", count: 5
    row = find("[data-vehicle-color-target=styleRow]")
    assert row.evaluate_script("this.scrollWidth > this.clientWidth"), "the row is wider than the screen: it scrolls"
    assert_equal page.evaluate_script("(document.querySelector('.style-row').style.display = 'none', document.documentElement.scrollWidth)"),
                 page.evaluate_script("(document.querySelector('.style-row').style.display = '', document.documentElement.scrollWidth)"),
                 "the row (its hidden radios too) doesn't make the page wider"
    assert_selector "[data-vehicle-color-target=pip][data-style=hatchback][data-on]"

    fill_in "Model", with: "Hymer"
    find("[data-body-style=suv]").click
    find("label", exact_text: "Red").click
    assert_selector "[data-vehicle-color-target=preview][src*='vehicles/suv_red']"
    assert_selector "[data-vehicle-color-target=stylePicture][data-style=rv][src*='vehicles/rv_red']"
    assert_selector "[data-vehicle-color-target=pip][data-style=suv][data-on]"
    shot "3-suv-red"

    find("[data-body-style=rv]").click
    assert_selector "[data-vehicle-color-target=preview][src*='vehicles/rv_red']"
    assert_selector "input[name='vehicle[color]'][value=red]:checked", visible: :all
    assert_selector "[data-vehicle-color-target=pip][data-on]", count: 1
    fill_in "Odometer now", with: "52000"
    find("button[type=submit]").click
    assert_selector "[data-vehicle-card] img[src*='vehicles/rv_red']"

    visit edit_household_vehicle_path(home, home.vehicles.find_by!(model: "Hymer"))
    assert_selector "input[name='vehicle[body_style]'][value=rv]:checked", visible: :all
    inside = find("[data-body-style=rv]").evaluate_script(<<~JS)
      (() => { const t = this.getBoundingClientRect(), r = this.parentElement.getBoundingClientRect()
               return t.left >= r.left - 1 && t.right <= r.right + 1 })()
    JS
    assert inside, "the saved RV's tile is scrolled into view"
    shot "4-edit-rv"
  end

  test "phone: the Vehicles tab shows the scooter, then the car once there is one" do
    home = households(:home)
    make_vehicle(home, kind: "scooter", color: "yellow", nickname: "Cuxi")
    sign_in
    visit household_vehicles_path(home)
    assert_selector "#tab-bar img[src*='vehicles/scooter_yellow']"
    shot "5-tab-scooter"
    make_vehicle(home, body_style: "suv", color: "silver", nickname: "RAV4")
    visit household_vehicles_path(home)
    assert_selector "#tab-bar img[src*='vehicles/suv_silver']"
    assert_selector "h1 img[src*='vehicles/suv_silver']"
    shot "6-tab-car"
  end
end
