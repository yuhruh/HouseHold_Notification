require "test_helper"

# Vehicles › Fill-ups, a page at a time: picking "10 a page" reloads with 10, Next › opens page 2, and
# on a computer the list is as wide as the page (the rules: test/integration/vehicle_fill_up_pages_test.rb)
class VehicleFillUpPagesSystemTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["VEHICLE_EXPORT_SHOTS"]

  # The whole page, top to bottom
  def shot(name)
    return unless SHOTS

    window = page.driver.browser.manage.window
    size = window.size
    window.resize_to(size.width, page.evaluate_script("document.documentElement.scrollHeight") + 140)
    page.save_screenshot(File.join(SHOTS, "#{name}.png"))
    window.resize_to(size.width, size.height)
  end

  setup do
    @home = households(:home)
    car = make_vehicle(@home, nickname: "Family car")
    blue = make_vehicle(@home, kind: "scooter", nickname: "Blue scooter", start_odometer: 8_000)
    today = Date.current
    24.times { |i| fill(car, (today - 6 * i).iso8601, 48_000 - 300 * i, 20.0 + i % 5, 30.0) }
    6.times { |i| fill(blue, (today - 1 - 20 * i).iso8601, 9_000 - 170 * i, 3.6, 29.0, discount: nil) }
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  test "phone: 20 a page, pick 10, then Next ›" do
    page.driver.browser.manage.window.resize_to(390, 844)
    visit household_vehicles_path(@home, view: "fill_ups", locale: "en")
    assert_selector "[data-fill-up-list] li", count: 20
    assert_selector "[data-fill-up-pages]", count: 2, text: "1–20 of 30"
    shot "p1-page-1"

    find("select#fill_ups_per").select("10 a page")
    assert_selector "[data-fill-up-pages]", count: 2, text: "1–10 of 30"
    assert_selector "[data-fill-up-list] li", count: 10

    all("[data-fill-up-pages]").last.find("a[rel=next]").click
    assert_selector "[data-fill-up-pages] [aria-current=page]", text: "2"
    assert_selector "[data-fill-up-list] li", count: 10
    shot "p2-page-2"
  end

  test "computer: the list is as wide as the page" do
    page.driver.browser.manage.window.resize_to(1440, 1000)
    visit household_vehicles_path(@home, view: "fill_ups", locale: "en")
    list = find("[data-fill-up-list]").rect.width
    tabs = find("[data-fill-up-list]").ancestor("[data-controller~='vehicle-export']").rect.width
    assert_in_delta tabs, list, 2
    shot "c1-computer"
  end
end
