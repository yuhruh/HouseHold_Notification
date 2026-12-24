require "test_helper"

class VisitTrackingTest < ActionDispatch::IntegrationTest
  CHROME = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36"
  IPHONE = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

  def browse(path, agent: CHROME, **headers)
    get path, headers: { "User-Agent" => agent, **headers }
  end

  def beacon_id = css_select("[data-controller=visit]").first&.attribute("data-visit-visit-value")&.value

  test "a public page records a visit and starts a way to sign up, without the IP address" do
    browse features_path(utm_source: "LinkedIn"), agent: IPHONE

    visit = PageVisit.sole
    assert_equal [ "features", "linkedin", "phone" ], [ visit.page, visit.source, visit.device ]
    assert_equal 16, visit.visitor_hash.length
    assert_not_includes PageVisit.column_names, "ip_address"
    journey = SignupJourney.sole
    assert_equal [ "linkedin", "features" ], [ journey.source, journey.landing ]
    assert journey.features_at
    assert beacon_id, "the page carries its beacon"

    browse guide_path, "Referer" => "http://www.example.com/features"
    assert_equal "internal", PageVisit.last.source
    assert_equal 1, SignupJourney.count, "the same journey, from its cookie"
    assert SignupJourney.sole.guide_at
  end

  test "the site the link was on, or direct" do
    browse root_path, "Referer" => "https://www.google.com/"
    browse privacy_path
    assert_equal %w[google.com direct], PageVisit.order(:id).pluck(:source)
  end

  # LinkedIn's lnkd.in hides the referrer and its app's browser sends none: the app's name in the browser
  # still says where the click came from. lnkd.in and the LinkedIn Android app count as LinkedIn in Stats
  test "a phone app's own browser counts as that app when there's no referrer" do
    linkedin = "#{IPHONE} [LinkedInApp]/9.31.1426"
    line = "Mozilla/5.0 (Linux; Android 15; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0 Mobile Safari/537.36 Line/14.20.1"
    facebook = "#{IPHONE} [FBAN/FBIOS;FBAV/480.0.0.42.104]"
    [ linkedin, line, facebook ].each { browse root_path, agent: it }
    browse root_path, agent: linkedin, "Referer" => "https://lnkd.in/"
    browse root_path, agent: IPHONE, "Referer" => "android-app://com.linkedin.android/"
    browse root_path, agent: IPHONE
    sources = PageVisit.order(:id).pluck(:source)
    assert_equal %w[linkedin line facebook lnkd.in com.linkedin.android direct], sources
    assert_equal %w[linkedin line facebook linkedin linkedin direct], sources.map { Analytics::Warehouse.place(it) }
  end

  test "one visitor counts once a day: the same browser gets the same hash today, another tomorrow" do
    browse root_path
    browse root_path
    travel 1.day
    browse root_path
    first, second, tomorrow = PageVisit.order(:id).pluck(:visitor_hash)
    assert_equal first, second
    assert_not_equal first, tomorrow
  end

  test "bots, prefetches, frames and people signed in aren't counted" do
    browse root_path, agent: "Googlebot/2.1 (+http://www.google.com/bot.html)"
    browse root_path, agent: ""
    browse features_path, "X-Sec-Purpose" => "prefetch"
    browse features_path, "Turbo-Frame" => "x"
    sign_in_as users(:alex)
    browse guide_path
    assert_equal 0, PageVisit.count
    assert_equal 0, SignupJourney.count
  end

  test "the beacon raises the seconds, sets the time zone once, and needs the page's signed id" do
    browse new_registration_path
    id = beacon_id

    post page_visits_path, params: { visit: id, seconds: 12, tz: "Europe/Madrid" }
    assert_response :no_content
    post page_visits_path, params: { visit: id, seconds: 5, tz: "Asia/Tokyo" }
    post page_visits_path, params: { visit: "forged", seconds: 999 }
    assert_response :no_content

    visit = PageVisit.sole
    assert_equal [ 12, "Europe/Madrid" ], [ visit.seconds, visit.time_zone ]
    assert_equal "Europe/Madrid", SignupJourney.sole.time_zone
    assert SignupJourney.sole.signup_view_at

    post page_visits_path, params: { visit: id, seconds: 99_999, tz: "Not/AZone" }
    assert_equal [ PageVisit::MAX_SECONDS, "Europe/Madrid" ], [ visit.reload.seconds, visit.time_zone ]

    travel 3.hours
    post page_visits_path, params: { visit: id, seconds: 20 }
    assert_equal PageVisit::MAX_SECONDS, visit.reload.seconds, "the signed id expires"
  end

  test "UTC isn't kept, so a later real zone still sets the country; old names are kept" do
    browse features_path
    id = beacon_id

    post page_visits_path, params: { visit: id, seconds: 3, tz: "Etc/UTC" }
    assert_nil PageVisit.sole.time_zone
    post page_visits_path, params: { visit: id, seconds: 4, tz: "Asia/Calcutta" }
    assert_equal "Asia/Calcutta", PageVisit.sole.time_zone
    assert_equal "Asia/Calcutta", SignupJourney.sole.time_zone
  end

  test "signing up finishes the journey and keeps where the person came from" do
    browse new_registration_path(utm_source: "portfolio")
    post registration_path, params: { user: { unconfirmed_email: "new@example.com", password: "password123", password_confirmation: "password123" } },
      headers: { "User-Agent" => CHROME }

    user = User.find_by!(unconfirmed_email: "new@example.com")
    assert_equal "portfolio", user.signup_source
    assert_equal user, SignupJourney.sole.user
    assert SignupJourney.sole.signed_up_at
  end

  test "signing in to the demo marks the journey" do
    users(:alex).update!(demo: true)
    browse new_session_path
    post session_path, params: { email_address: users(:alex).email_address, password: "password123" }
    assert SignupJourney.sole.demo_at
  end

  test "Find counts once a day per browser; an export every time" do
    sign_in_as users(:alex)
    home = households(:home)
    get household_spendings_path(home, find: 1, q: "a")
    get household_spendings_path(home, find: 1, q: "ab")
    get household_spending_export_path(home, format: :csv, pick: "all")
    get household_spending_export_path(home, format: :csv, pick: "all")

    assert_equal({ "spending.find" => 1, "spending.export" => 2 }, FeatureUse.where(household: home).pluck(:feature_key, :uses).to_h)
  end
end
