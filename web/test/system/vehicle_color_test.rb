require "test_helper"

# Add a vehicle: tapping a color redraws the Car button and the preview at once (vehicle_color_controller)
class VehicleColorTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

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
    assert_selector "[data-vehicle-color-target=preview][src*='vehicles/car_red']"
    assert_selector "[data-vehicle-color-target=picture][data-kind=car][src*='vehicles/car_red']"
    assert_selector "[data-vehicle-color-target=picture][data-kind=scooter][src*='icons/scooter']"

    find("label", text: "Scooter").click
    assert_selector "[data-vehicle-color-target=preview][src*='vehicles/scooter_red']"
    assert_selector "[data-vehicle-color-target=picture][data-kind=car][src*='icons/focus']"

    find("label", text: /None\z/).click
    assert_selector "[data-vehicle-color-target=name]", text: /\AAltis\z/
    assert_selector "[data-vehicle-color-target=preview][src*='icons/scooter']"
  end
end
