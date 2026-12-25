require "test_helper"

# The reports a public page sends back in a real browser: its time zone as soon as it opens, then its
# seconds in view when it's left
class VisitBeaconTest < ActionDispatch::SystemTestCase
  # Its own browser: one shared with another class would keep Headless Chrome's name
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 900 ], options: { name: :visit_beacon_chrome } do |options|
    # Headless Chrome names itself, and VisitTracking leaves bots out
    options.add_argument("--user-agent=Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36")
  end

  test "a public page reports its time zone as soon as it opens, and its seconds when it's left" do
    # CI's Chrome is in UTC, which says no country and isn't kept
    page.driver.browser.execute_cdp("Emulation.setTimezoneOverride", timezoneId: "Europe/Madrid")
    visit features_path
    assert_selector "[data-controller=visit]", visible: :all

    visit_row = PageVisit.find_by!(page: "features")
    Timeout.timeout(5) { sleep 0.1 until visit_row.reload.time_zone }
    assert_equal [ "Europe/Madrid", 0 ], [ visit_row.time_zone, visit_row.seconds ], "before the page is hidden or closed"

    sleep 1.2
    visit guide_path
    Timeout.timeout(5) { sleep 0.1 until visit_row.reload.seconds.to_i >= 1 }
    assert_operator visit_row.seconds, :>=, 1
  end

  # Turbo prefetches a link on hover and shows that copy on click: the page's first report creates it
  test "a page opened by clicking a prefetched link is counted" do
    page.driver.browser.execute_cdp("Emulation.setTimezoneOverride", timezoneId: "Europe/Madrid")
    visit root_path
    assert_selector "[data-controller=visit]", visible: :all
    link = find("a[href='#{features_path}']", match: :first)
    link.hover
    sleep 0.5
    link.click
    assert_current_path features_path

    Timeout.timeout(5) { sleep 0.1 until PageVisit.exists?(page: "features") }
    opened = PageVisit.find_by!(page: "features")
    Timeout.timeout(5) { sleep 0.1 until opened.reload.time_zone }
    assert_equal [ "internal", "Europe/Madrid" ], [ opened.source, opened.time_zone ]
    assert_equal PageVisit.find_by!(page: "home").visitor_hash, opened.visitor_hash
  end
end
