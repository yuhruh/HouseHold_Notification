require "test_helper"

# Log a fill-up: as you type, the form works out what was paid, this tank's km/L and cost per km, and the
# price per litre against the last fill-up of the same fuel; it questions an odometer below the last one
# and a big gap (fuel_form_controller). + Log a fill-up asks Scan or Type once and remembers it
class FuelFormTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["FUEL_SHOTS"]

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  test "phone: the paid amount, km/L and the price change as you type; Type it in is remembered" do
    home = households(:home)
    users(:alex).update!(locale: "en") if users(:alex).respond_to?(:locale=)
    car = make_vehicle(home, tank_litres: 50)
    mock_car_fill_ups(car)
    sign_in

    visit household_vehicles_path(home, locale: "en")
    shot "1-overview"
    find("[data-vehicle-card]", text: /Car|汽車/).find("a[data-log-fill-up]").click
    assert_selector "dialog[open]"
    shot "2-how"
    find("dialog[open] a[data-fill-up-way-way-param=type]").click

    assert_selector "form[data-controller=fuel-form]"
    find("#fill_up_odometer").set("42950")
    assert_selector "[data-fuel-form-target=odometerNote]", text: /42,566.*\+384/
    find("#fill_up_litres").set("26")
    find("#fill_up_unit_price").set("30.5")
    find("#fill_up_discount_value").set("1")
    # 26 × 30.5 = 793, less 26 × 1 = 767; 384 km on 26 L; 767 / 26 = 29.5 against 29.1 last time
    assert_selector "[data-fuel-form-target=paidOut]", text: "NT$767"
    assert_selector "[data-fuel-form-target=kml]", text: "14.8 km/L"
    assert_selector "[data-fuel-form-target=change]", text: /NT\$29\.5\/L.*▲ 0\.4/
    shot "3-typed"

    find("#fill_up_odometer").set("42000")
    assert_selector "[data-fuel-form-target=odometerWarn]", visible: true
    find("#fill_up_odometer").set("45000")
    assert_selector "[data-fuel-form-target=missedRow]:not(.hidden)"
    find("#fill_up_odometer").set("42950")
    find("#fill_up_litres").set("60")
    assert_selector "[data-fuel-form-target=litresWarn]", visible: true
    find("#fill_up_litres").set("26")

    find("button[type=submit]", text: /Save fill-up|儲存加油紀錄/).click
    assert_selector "[data-fill-up-list]", wait: 5
    assert_equal 767, car.fill_ups.order(:odometer).last.paid
    shot "4-saved"

    # Remembered: the car's button goes straight to the form now
    visit household_vehicles_path(home)
    find("[data-vehicle-card]", text: /Car|汽車/).find("a[data-log-fill-up]").click
    assert_selector "form[data-controller=fuel-form]"
    assert_no_selector "dialog[open]"
  end
end
