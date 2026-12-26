require "test_helper"

# Check For Updates on one device, the others follow without a press: the press is noted on the server;
# a page of yours rendered before it updates at once when it comes back to the screen (or on its next
# check), where you were; a page left open with no press updates itself after 20 s untouched; a changed
# form is never reloaded. "A new build" is played by telling the open page its own build is older.
class AppUpdateEverywhereTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1200, 800 ]

  setup { @alex = users(:alex) }

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  # This page was rendered with an older build; a marker tells a reload apart from the same page
  def older_build!
    execute_script(<<~JS)
      document.body.setAttribute("data-app-update-build-value", "older")
      window.__samePage = true
    JS
  end

  def back_on_screen! = execute_script(%(document.dispatchEvent(new Event("visibilitychange"))))
  def same_page? = evaluate_script("window.__samePage === true")

  def assert_reloaded(wait: 5)
    Timeout.timeout(wait) { sleep 0.1 while same_page? }
  rescue Timeout::Error
    flunk "the page didn't reload"
  end

  test "pressing Check For Updates notes it for your other devices, and updates this one" do
    sign_in
    visit about_path
    assert_text "You have the latest version."
    assert_nil @alex.reload.update_everywhere_at

    older_build!
    click_on "Check For Updates"
    assert_reloaded
    assert_in_delta Time.current, @alex.reload.update_everywhere_at, 10
  end

  test "pressed on another device: this page updates as it comes back to the screen, at the same spot" do
    sign_in
    visit household_settings_path(households(:home))
    execute_script("window.scrollTo(0, 300)")
    older_build!
    @alex.update!(update_everywhere_at: Time.current)

    back_on_screen!
    assert_reloaded
    assert_selector "[data-app-update-target=bar][hidden]", visible: :all
    assert_equal household_settings_path(households(:home)), page.current_path
    assert_in_delta 300, evaluate_script("window.scrollY"), 2
  end

  test "pressed elsewhere but you're typing: nothing is lost, Update Now waits for you" do
    sign_in
    visit general_household_settings_path(households(:home))
    field = find("input[type=text]:not([data-app-update-ignore] *)", match: :first)
    field.set("#{field.value} draft")
    older_build!
    @alex.update!(update_everywhere_at: Time.current)

    back_on_screen!
    assert_text "A new version is ready. Update when you've saved your changes."
    assert_button "Update Now"
    sleep 1
    assert same_page?
  end

  test "no press since this page opened: it waits until the page has been left alone for 20 s, then updates" do
    sign_in
    visit household_settings_path(households(:home))
    @alex.update!(update_everywhere_at: 1.hour.ago)
    older_build!

    back_on_screen!
    sleep 6
    assert same_page?, "reloaded while the page was still being used"

    # 20 s with no tap, key or scroll
    execute_script(<<~JS)
      Stimulus.getControllerForElementAndIdentifier(document.body, "app-update").touchedAt = Date.now() - 21000
    JS
    assert_reloaded(wait: 8)
  end
end
