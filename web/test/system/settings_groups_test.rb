require "test_helper"

# Ledger settings menu (on a section's page) on a 1280px screen: clicking a group heading folds it, it's saved on the account,
# and the next visit opens with it folded. SETTINGS_SHOTS=dir saves screenshots
class SettingsGroupsSystemTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 1000 ]

  setup do
    @alex = users(:alex)
    @alex.update!(locale: "en", settings_folded: [])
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
    return unless (dir = ENV["SETTINGS_SHOTS"])
    sleep 0.3
    page.save_screenshot(File.join(dir, "#{name}.png"))
  end

  test "fold Bills, it's saved, and the next visit opens folded" do
    sign_in
    visit general_household_settings_path(@home)
    assert_link "Auto-pay"
    shot "1_open"

    find("#settings-group-bills-menu").click
    assert_selector "#settings-group-bills-menu[aria-expanded=false]"
    assert_no_link "Auto-pay"
    page.document.synchronize(5) { @alex.reload.settings_folded == %w[bills] or raise Capybara::ExpectationNotMet, "not saved yet" }
    shot "2_folded"

    visit household_members_path(@home)
    assert_selector "#settings-group-bills-menu[aria-expanded=false]"
    assert_no_link "Auto-pay"
    shot "3_next_visit"

    find("#settings-group-bills-menu").click
    assert_link "Auto-pay"
    page.document.synchronize(5) { @alex.reload.settings_folded.empty? or raise Capybara::ExpectationNotMet, "not saved yet" }
  end
end
