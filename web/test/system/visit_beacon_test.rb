require "test_helper"

# The beacon a public page sends back in a real browser: its seconds in view and the browser's time zone
class VisitBeaconTest < ActionDispatch::SystemTestCase
  # Its own browser: one shared with another class would keep Headless Chrome's name
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 900 ], options: { name: :visit_beacon_chrome } do |options|
    # Headless Chrome names itself, and VisitTracking leaves bots out
    options.add_argument("--user-agent=Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36")
  end

  test "leaving a public page sends its time zone and seconds" do
    # CI's Chrome is in UTC, which says no country and isn't kept
    page.driver.browser.execute_cdp("Emulation.setTimezoneOverride", timezoneId: "Europe/Madrid")
    visit features_path
    assert_selector "[data-controller=visit]", visible: :all
    sleep 1.2
    visit guide_path

    visit_row = PageVisit.find_by!(page: "features")
    Timeout.timeout(5) { sleep 0.1 until visit_row.reload.time_zone }
    assert_equal "Europe/Madrid", visit_row.time_zone
    assert_operator visit_row.seconds, :>=, 1
  end
end
