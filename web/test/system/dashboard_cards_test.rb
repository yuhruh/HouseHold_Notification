require "test_helper"

# Ledger home cards in a browser: ✕ on a starter card leaves an Undo line and saves on the account, Undo
# brings it back; nothing runs past the edge at 1280, 390 or 320px. DASHBOARD_SHOTS=dir saves screenshots
class DashboardCardsSystemTest < ActionDispatch::SystemTestCase
  include VehicleTestHelper
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 1000 ]

  setup do
    @alex = users(:alex)
    @alex.update!(locale: "en", dashboard_hidden: [])
    @home = households(:home)
  end

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  def shot(name)
    return unless (dir = ENV["DASHBOARD_SHOTS"])
    sleep 0.3
    page.save_screenshot(File.join(dir, "#{name}.png"))
  end

  def width(px)
    page.driver.browser.manage.window.resize_to(px, 1000)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: px, height: 1000, deviceScaleFactor: 1, mobile: px < 768)
  end

  def assert_no_overflow
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "the page runs past the screen edge"
  end

  test "✕ hides a starter with Undo, saved on the account; fits at 1280, 390 and 320" do
    SpendingKind.seed_for(@alex, @home)
    @home.spendings.create!(user: @alex, kind: @home.spending_kinds.find_by!(user: @alex, name_zh: "餐飲"), spent_on: @home.today, amount: 1850)
    sign_in
    visit household_path(@home)
    assert_selector "[data-testid=card-spending]"
    assert_selector "[data-testid=starter-vehicles]"
    assert_no_overflow
    shot "1280"

    within("[data-testid=starter-vehicles]") { click_on "✕" }
    assert_text "Vehicles hidden from your dashboard."
    page.document.synchronize(5) { @alex.reload.dashboard_hidden == %w[vehicles] or raise Capybara::ExpectationNotMet, "not saved yet" }
    shot "1280_hidden"
    within("[data-testid=starter-vehicles]") { click_on "Undo" }
    assert_link "Add a vehicle ›"
    page.document.synchronize(5) { @alex.reload.dashboard_hidden.empty? or raise Capybara::ExpectationNotMet, "not saved yet" }

    [ 390, 320 ].each do |px|
      width(px)
      visit household_path(@home)
      assert_selector "[data-testid=card-spending]"
      assert_no_overflow
      shot px.to_s
    end
  end
end
