require "test_helper"

# "✓ Last used: Sam · 2 bottles · Jan 01" (supply_last_used): above the buttons on a phone, under them
# on a computer, and hidden while the ✓ line with Undo says the same
class SupplyLastUsedTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["LAST_USED_SHOTS"]

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  test "phone, small phone and computer show the newest Used; after Used the ✓ line shows instead" do
    users(:alex).update!(locale: "en")
    home = households(:home)
    coffee = home.supplies.create!(name: "Coffee", unit: "bottle", level: 28, level_at: 3.days.ago, guess_days_per_unit: 1)
    travel_to(3.days.ago) { Supplies::RecordCount.call(coffee, 28, user: users(:alex)) }
    travel_to(1.day.ago) { Supplies::RecordCount.used_one(coffee.reload, user: users(:google_only), amount: 2) }
    day = I18n.l(1.day.ago.in_time_zone("Asia/Taipei").to_date, format: :supply_day, locale: :en)
    row = "#row_supply_#{coffee.id}"
    sign_in

    page.current_window.resize_to(390, 844)
    visit household_supplies_path(home, tab: "all")
    assert_selector "#{row} [data-last-used]", text: "Last used: Sam · 2 bottles · #{day}", count: 1
    shot "1-phone"

    find("summary[aria-label='Used 1 bottle: Coffee']").click
    within("#{row} details[open]") { find("button[type=submit]", text: "Save: used 1 bottle").send_keys(:enter) }
    assert_selector "#{row} [role=status]", text: "Used 1", wait: 5
    assert_no_selector "#{row} [data-last-used]"
    shot "2-after-used"

    # Chrome won't make a window 320 wide: the page is told it is one
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 320, height: 700, deviceScaleFactor: 1, mobile: true)
    visit household_supplies_path(home, tab: "all")
    assert_selector "#{row} [data-last-used]", text: "Last used: Alex · 1 bottle", count: 1
    shot "3-small"
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")

    page.current_window.resize_to(1280, 800)
    visit household_supplies_path(home, tab: "all")
    assert_selector "#{row} [data-last-used]", text: "Last used: Alex · 1 bottle", count: 1
    shot "4-computer"
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.current_window.resize_to(390, 844)
  end
end
