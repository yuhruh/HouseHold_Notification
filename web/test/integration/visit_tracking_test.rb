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

  test "frames and people signed in aren't counted; a prefetch gets no row until its page opens" do
    browse features_path, "Turbo-Frame" => "x"
    browse features_path, "X-Sec-Purpose" => "prefetch"
    assert beacon_id, "a prefetched page still carries its beacon"
    sign_in_as users(:alex)
    browse guide_path
    assert_equal 0, PageVisit.count
    assert_equal 0, SignupJourney.count
  end

  test "a bot gets a row marked bot, once a day per page, and no journey or beacon" do
    3.times { browse root_path, agent: "Googlebot/2.1 (+http://www.google.com/bot.html)" }
    browse features_path, agent: "Googlebot/2.1 (+http://www.google.com/bot.html)"
    browse root_path, agent: ""
    assert_nil beacon_id

    assert_equal [ [ "home", true ], [ "features", true ], [ "home", true ] ], PageVisit.order(:id).pluck(:page, :bot)
    assert_equal 0, SignupJourney.count
    travel 1.day
    browse root_path, agent: "Googlebot/2.1 (+http://www.google.com/bot.html)"
    assert_equal 4, PageVisit.count, "a new day, a new row"
  end

  # The 22:28 visitor of Dec 24: a scraper with a name from an old list. Real Chrome on a computer says
  # Mac OS X 10_15_7 and Chrome/NNN.0.0.0; phones' in-app browsers do send full builds and stay people
  test "a made-up desktop browser name is a bot; real browsers and phone apps aren't" do
    fake = [
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_4_1) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.6998.45 Safari/537.36",
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.6099.109 Safari/537.36",
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 13_2) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/161.0.0.0 Safari/537.36"
    ]
    real = [
      CHROME, IPHONE,
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/161.0.0.0 Safari/537.36 Edg/161.0.0.0",
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15",
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 10.15; rv:135.0) Gecko/20100101 Firefox/135.0",
      "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/131.0.6778.135 Mobile Safari/537.36 [FB_IAB/FB4A;FBAV/489.0.0.66.81;]"
    ]
    (fake + real).each { browse privacy_path, agent: it }
    assert_equal [ true ] * fake.size + [ false ] * real.size, PageVisit.order(:id).pluck(:bot)
  end

  test "the page reports back at once with 0 seconds, then raises them; the zone is set once" do
    browse new_registration_path
    token = beacon_id

    post page_visits_path, params: { visit: token, seconds: 0, tz: "Europe/Madrid" }
    assert_response :no_content
    visit = PageVisit.sole
    assert_equal [ 0, "Europe/Madrid" ], [ visit.seconds, visit.time_zone ], "0 seconds is kept: the page reported back"
    journey = SignupJourney.sole
    assert journey.reported_at
    assert_equal "Europe/Madrid", journey.time_zone
    assert journey.signup_view_at

    post page_visits_path, params: { visit: token, seconds: 12, tz: "Asia/Tokyo" }
    post page_visits_path, params: { visit: token, seconds: 5 }
    post page_visits_path, params: { visit: "forged", seconds: 999 }
    assert_response :no_content
    assert_equal [ 12, "Europe/Madrid" ], [ visit.reload.seconds, visit.time_zone ]

    post page_visits_path, params: { visit: token, seconds: 99_999, tz: "Not/AZone" }
    assert_equal [ PageVisit::MAX_SECONDS, "Europe/Madrid" ], [ visit.reload.seconds, visit.time_zone ]
    assert_equal 1, PageVisit.count
  end

  test "a visit is a person's only once the page is touched: engaged=1 marks it and its journey, once" do
    browse root_path
    token = beacon_id
    post page_visits_path, params: { visit: token, seconds: 0, tz: "Asia/Taipei" }
    visit = PageVisit.sole
    journey = SignupJourney.sole
    assert_equal [ false, false ], [ visit.engaged, journey.engaged ], "ran, but not touched yet"

    post page_visits_path, params: { visit: token, seconds: 3, tz: "Asia/Taipei", engaged: "1" }
    assert_equal [ true, true ], [ visit.reload.engaged, journey.reload.engaged ]
    post page_visits_path, params: { visit: token, seconds: 9 }
    assert visit.reload.engaged, "a later report without engaged doesn't take it back"

    # a visit from before this was asked (engaged nil) stays nil, and keeps being counted as before
    old = PageVisit.create!(visited_on: Date.current, page: "home", source: "direct", device: "phone", visitor_hash: "old", seconds: 4)
    old.record_view!(seconds: 5, time_zone: "Asia/Taipei", engaged: true)
    assert_nil old.reload.engaged
  end

  test "the beacon is taken for 12 hours, so a tab left open overnight still counts" do
    browse features_path
    token = beacon_id
    travel 11.hours
    post page_visits_path, params: { visit: token, seconds: 40 }
    assert_equal 40, PageVisit.sole.seconds
    travel 2.hours
    post page_visits_path, params: { visit: token, seconds: 50 }
    assert_equal 40, PageVisit.sole.seconds, "too old"
  end

  # Turbo fetches a link on hover; the click then shows that page without asking again (Dec 25: Guide
  # and Privacy opened this way were never counted)
  test "a page opened from a prefetch is created by its first report, with the journey's step" do
    browse root_path
    post page_visits_path, params: { visit: beacon_id, seconds: 0, tz: "Asia/Taipei" }
    browse guide_path, "X-Sec-Purpose" => "prefetch", "Referer" => "http://www.example.com/"
    token = beacon_id
    assert_equal 1, PageVisit.count
    assert_nil SignupJourney.sole.guide_at

    post page_visits_path, params: { visit: token, seconds: 0, tz: "Asia/Taipei" }, headers: { "User-Agent" => CHROME }
    post page_visits_path, params: { visit: token, seconds: 7, tz: "Asia/Taipei" }, headers: { "User-Agent" => CHROME }
    guide = PageVisit.find_by!(page: "guide")
    assert_equal [ "internal", "computer", 7, "Asia/Taipei" ], [ guide.source, guide.device, guide.seconds, guide.time_zone ]
    assert_equal PageVisit.find_by!(page: "home").visitor_hash, guide.visitor_hash, "the same visitor"
    assert_equal 2, PageVisit.count, "one row for all its reports"
    assert SignupJourney.sole.guide_at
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
