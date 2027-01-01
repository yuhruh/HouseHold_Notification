require "test_helper"

# The public home page (H1): a visitor who taps or scrolls counts as a person (visit_controller's engaged
# report, S1), and Try the demo signs in to the shared demo account in one tap (DemoSessionsController)
class HomeTryDemoTest < ActionDispatch::SystemTestCase
  # Headless Chrome names itself HeadlessChrome, which VisitTracking counts as a bot: this one says iPhone
  # (its own driver name, so it isn't another test's browser reused)
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ], options: { name: :iphone_chrome } do |options|
    options.add_argument("--user-agent=Mozilla/5.0 (iPhone; CPU iPhone OS 18_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Mobile/15E148 Safari/604.1")
  end

  test "phone: a tap marks the visit a person's; Try the demo opens the demo home, signed in" do
    demo = User.create!(demo: true, email_address: "demo@example.com", email_confirmed_at: Time.current, display_name: "Demo",
      password: "password123", password_confirmation: "password123", time_zone: User::DEFAULT_TIME_ZONE)
    home = Households::Create.call(user: demo, params: { name: "Demo Home", default_currency: "TWD" })

    visit root_path(lang: "en")
    assert_selector "h1", text: "Bills, spending and supplies, for the whole home"
    assert_selector "img[alt^='Spending']"
    Timeout.timeout(5) { sleep 0.1 until PageVisit.where(page: "home").where.not(seconds: nil).exists? }
    assert_equal false, PageVisit.find_by!(page: "home").engaged, "loaded, not touched yet"

    find("h1").click # a tap anywhere (a scroll counts too, when the page is taller than the window)
    # the same report marks the visit, then the journey: wait for both
    Timeout.timeout(5) { sleep 0.1 until PageVisit.find_by!(page: "home").engaged && SignupJourney.sole.engaged }

    click_on "Try the demo: no sign-up"
    assert_current_path household_path(home), wait: 10
    assert_text "Demo Home"
    assert SignupJourney.sole.demo_at
  end
end
