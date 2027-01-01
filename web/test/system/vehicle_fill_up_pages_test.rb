require "test_helper"

# Vehicles › Fill-ups, a year a page, each month folded but this one: clicking a month opens it, Open all
# opens every month and then says Fold all, and on a computer the list is as wide as the page (the rules:
# test/integration/vehicle_fill_up_pages_test.rb)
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

  # Signed in first, on the real clock (so the login cookie never expires in the browser), then the
  # server's clock goes to late June: this year has several months of fill-ups whatever today is (on
  # Jan 1 it had one fill-up and no month to fold)
  setup do
    @home = households(:home)
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
    travel_to Time.zone.local(2026, 6, 20, 12)
    car = make_vehicle(@home, nickname: "Family car")
    blue = make_vehicle(@home, kind: "scooter", nickname: "Blue scooter", start_odometer: 8_000)
    today = Date.current
    24.times { |i| fill(car, (today - 6 * i).iso8601, 48_000 - 300 * i, 20.0 + i % 5, 30.0) }
    6.times { |i| fill(blue, (today - 1 - 20 * i).iso8601, 9_000 - 170 * i, 3.6, 29.0, discount: nil) }
  end

  test "phone: this month open, click a month to open it, Open all and Fold all" do
    page.driver.browser.manage.window.resize_to(390, 844)
    visit household_vehicles_path(@home, view: "fill_ups", locale: "en")
    assert_selector "details[data-month][open]", count: 1
    assert_selector "[data-fill-up-pages]", text: /#{Date.current.year}: \d+ fill-ups/
    shot "p1-folded"

    folded = first("details[data-month]:not([open])")
    month = folded["data-month"]
    folded.find("summary").click
    assert_selector "details[data-month='#{month}'][open] li", minimum: 1
    shot "p2-one-open"

    click_on "Open all"
    assert_no_selector "details[data-month]:not([open])"
    click_on "Fold all"
    assert_no_selector "details[data-month][open]"
    assert_button "Open all"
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
