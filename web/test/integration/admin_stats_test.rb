require "test_helper"

class AdminStatsTest < ActionDispatch::IntegrationTest
  W = Analytics::Warehouse

  setup do
    travel_to Time.find_zone("Asia/Taipei").local(2026, 12, 21, 10)
    @admin = users(:alex)
    ENV["ADMIN_EMAILS"] = " Someone@Example.com , #{@admin.email_address.upcase} "
  end

  teardown { ENV.delete("ADMIN_EMAILS") }

  def yesterday = Date.new(2026, 12, 20)

  test "only the people in ADMIN_EMAILS are admins, never the demo account" do
    assert @admin.admin?
    assert_not users(:google_only).admin?
    @admin.update!(demo: true)
    assert_not @admin.admin?
    ENV.delete("ADMIN_EMAILS")
    assert_not users(:google_only).admin?
  end

  test "anyone else gets the 404 page and no tab, signed in or not" do
    get admin_stats_path
    assert_response :not_found

    sign_in_as users(:google_only)
    get admin_stats_path
    assert_response :not_found
    get account_path
    assert_select "a[href=?]", admin_stats_path, count: 0
  end

  test "the admin sees the tab and every tab of the page, in each period" do
    households(:home).supplies.create!(name: "Lux", unit: "bottle", level: 1, category: SupplyCategory.named(households(:home), "洗髮精"),
      created_by: @admin, created_at: yesterday.in_time_zone(W::ZONE) + 9.hours)
    PageVisit.create!(visited_on: yesterday, page: "features", source: "google.com", device: "phone", visitor_hash: "a", seconds: 30, time_zone: "Europe/Madrid")
    SignupJourney.create!(token: "t", source: "google.com", landing: "features", device: "phone", time_zone: "Europe/Madrid",
      first_seen_at: yesterday.in_time_zone(W::ZONE) + 10.hours, features_at: Time.current).signed_up!(users(:newbie))
    W.build(yesterday - 30, yesterday)

    sign_in_as @admin
    get account_path
    assert_select "a[href=?]", admin_stats_path, minimum: 1

    Admin::StatsController::TABS.each do |tab|
      Analytics::Stats::PERIODS.each do |period|
        get admin_stats_path(tab:, period:)
        assert_response :success, "#{tab} #{period}"
      end
    end

    get admin_stats_path(tab: "features", by: "household")
    assert_select "td", text: "新增品項"
    get admin_stats_path(tab: "visitors")
    assert_select "[data-place=google]", text: /Google/
    get admin_stats_path(tab: "countries")
    assert_select "td", text: /西班牙/
    assert_select "svg path", minimum: 150
    assert_select "svg path.fill-blue-900 title", text: /台灣/, count: 1
    get admin_stats_path(tab: "countries", map: "visitors")
    assert_select "svg path.fill-blue-900 title", text: /西班牙: 1/
    assert_select "a[href*='map=visitors'][aria-current]"
  end

  # Dec 24: 9 "Unknown" visitors were scrapers that never ran the page, and a person who closed the
  # browser before the page reported back. Now the page reports at once, and what never ran it is a bot
  # Jan 1: 19 of 21 "visitors" were one scanner in Los Angeles, running each page ~5 s in a real browser
  # without touching it. Now a person is a visit that was scrolled, tapped, clicked or typed in
  test "S1: a page that ran but was never touched is set aside as untouched; older visits count as before" do
    visit = ->(hash, **attrs) { PageVisit.create!(visited_on: yesterday, page: "home", source: "direct", device: "computer", visitor_hash: hash, seconds: 5, time_zone: "America/Los_Angeles", **attrs) }
    visit.call("person", engaged: true, time_zone: "Asia/Taipei")
    visit.call("scanner1", engaged: false)
    visit.call("scanner2", engaged: false)
    visit.call("before-s1")
    visit.call("crawler", bot: true, seconds: nil, time_zone: nil)
    journey = ->(token, **attrs) { SignupJourney.create!(token:, source: "direct", landing: "home", device: "computer", first_seen_at: yesterday.in_time_zone(W::ZONE) + 9.hours, reported_at: Time.current, **attrs) }
    journey.call("person", engaged: true)
    journey.call("scanner", engaged: false)
    journey.call("before-s1")
    journey.call("demo", engaged: false, demo_at: Time.current)
    W.build(yesterday - 6, yesterday)

    stats = Analytics::Stats.new("7d")
    assert_equal 2, stats.tiles[:visitors].value, "the person and the visit from before S1"
    assert_equal({ "untouched" => 2, "said" => 1 }, stats.bots_by_reason)
    assert_equal 3, stats.bots
    assert_equal 3, stats.funnel[:visited], "the untouched journey isn't a visitor; trying the demo is"

    sign_in_as @admin
    get admin_stats_path(tab: "countries", period: "7d")
    assert_select "details[data-testid=countries-bots] summary", text: "另外排除、不算訪客：3 個機器人 ▾"
    assert_select "li[data-bot-reason=untouched]:first-child", text: "2 個執行了頁面，但完全沒碰（沒有捲動、點按或打字）"
  end

  test "bots and pages nothing ran aren't visitors: their own row; Unknown is a report with no time zone" do
    visit = ->(hash, **attrs) { PageVisit.create!(visited_on: yesterday, page: "home", source: "direct", device: "computer", visitor_hash: hash, **attrs) }
    visit.call("person", seconds: 0, time_zone: "Asia/Taipei")
    visit.call("utc", seconds: 4)
    visit.call("old-zero", time_zone: "Europe/Madrid")
    visit.call("scraper")
    visit.call("crawler", bot: true)
    visit.call("crawler", bot: true, page: "features")
    journey = ->(token, **attrs) { SignupJourney.create!(token:, source: "direct", landing: "home", device: "computer", first_seen_at: yesterday.in_time_zone(W::ZONE) + 9.hours, **attrs) }
    journey.call("ran", reported_at: Time.current)
    journey.call("scraper")
    journey.call("demo", demo_at: Time.current)
    W.build(yesterday - 6, yesterday)

    stats = Analytics::Stats.new("7d")
    assert_equal 3, stats.tiles[:visitors].value
    assert_equal 2, stats.bots
    assert_equal({ "TW" => 1, "ES" => 1, nil => 1 }, stats.countries.to_h { [ it[:code], it[:visitors] ] }.select { |_, n| n.positive? })
    assert_equal 2, stats.funnel[:visited], "the scraper's journey isn't a new visitor"
    assert_equal [ 3 ], stats.pages.map { it[:visitors] }

    sign_in_as @admin
    get admin_stats_path(tab: "countries", period: "7d")
    assert_select "details[data-testid=countries-bots] summary", text: "另外排除、不算訪客：2 個機器人 ▾"
    assert_select "[data-bot-reason=said]", text: "1 個自稱機器人，或用了假的瀏覽器名稱"
    assert_select "[data-bot-reason=never_ran]", text: "1 個沒有執行頁面"
  end

  test "counts: active people and households, who uses which areas, the funnel" do
    home = households(:home)
    home.supplies.create!(name: "Lux", unit: "bottle", level: 1, category: SupplyCategory.named(home, "洗髮精"),
      created_by: @admin, created_at: yesterday.in_time_zone(W::ZONE) + 9.hours)
    SignupJourney.create!(token: "t", source: "linkedin", landing: "home", device: "phone",
      first_seen_at: yesterday.in_time_zone(W::ZONE), features_at: Time.current, demo_at: Time.current)
    W.build(yesterday - 6, yesterday)

    stats = Analytics::Stats.new("7d")
    assert_equal (yesterday - 6)..yesterday, stats.days
    assert_equal 1, stats.tiles[:people].value
    assert_equal 1, stats.tiles[:households].value
    assert_equal 0, stats.tiles[:people].previous
    assert_equal 1, stats.active_people_by_bucket[yesterday]
    assert_equal 1, stats.active_households_by_bucket[yesterday]

    # A second person in the same household: still one household, two people
    home.supplies.create!(name: "Soap", unit: "bottle", level: 1, category: SupplyCategory.named(home, "洗髮精"),
      created_by: users(:google_only), created_at: yesterday.in_time_zone(W::ZONE) + 11.hours)
    W.build(yesterday, yesterday)
    stats = Analytics::Stats.new("7d")
    assert_equal 2, stats.active_people_by_bucket[yesterday]
    assert_equal 1, stats.active_households_by_bucket[yesterday]
    combos = stats.combinations
    assert_equal({ [ false, false, false, true ] => 2 }, combos[:rows].to_h)
    assert_equal 2, combos[:per_area]["supplies"]
    assert_equal({ visited: 1, saw_features: 1, tried_demo: 1, viewed_signup: 0, signed_up: 0, confirmed: 0, first_entry: 0 }, stats.funnel)
    assert_equal :day, stats.bucket
    assert_equal :week, Analytics::Stats.new("30d").bucket
    assert_equal 12, Analytics::Stats.new("12m").buckets.size
    assert_nil Analytics::Stats.new("all").previous_days
  end

  test "how far new visitors got, by place: All first, a site's names together, the smallest in Other" do
    journey = ->(source, n, **steps) { n.times { SignupJourney.create!(token: SecureRandom.hex(6), source:, landing: "home", device: "phone", first_seen_at: yesterday.in_time_zone(W::ZONE) + 9.hours, reported_at: Time.current, **steps) } }
    journey.call("linkedin", 2, features_at: Time.current)
    journey.call("lnkd.in", 2)
    journey.call("com.linkedin.android", 1, features_at: Time.current, demo_at: Time.current)
    journey.call("line.me", 2)
    journey.call("direct", 1)
    journey.call("google.com", 1)
    journey.call("t.co", 1)
    W.build(yesterday - 6, yesterday)

    rows = Analytics::Stats.new("7d").funnel_by_place
    assert_equal [ [ "all", 10 ], [ "linkedin", 5 ], [ "line", 2 ], [ "direct", 1 ], [ "other", 2 ] ], rows.map { [ it[:place], it[:steps][:visited] ] }
    assert_equal [ 5, 3, 1, 0 ], rows.second[:steps].values_at(:visited, :saw_features, :tried_demo, :signed_up)
    assert_equal 7, rows.first[:steps].size

    sign_in_as @admin
    get admin_stats_path(tab: "visitors", period: "7d")
    assert_select "[data-funnel-places] li", 5
    assert_select "[data-funnel-steps] .-rotate-40", 7, "the step names lean, so they never run into each other"
    assert_select "[data-place=linkedin] [data-signed-up].bg-mauve-200", text: "0 人註冊"
    assert_select "[data-place=linkedin]", text: /LinkedIn/ do
      assert_select "[data-bar]", 7
    end
    assert_select "[data-place=linkedin][aria-label=?]", "LinkedIn: 第一次打開公開頁 5, 看了功能介紹 3, 試了示範帳號 1, 打開註冊頁 0, 完成註冊 0, 確認了 Email 0, 記了第一筆 0"
    assert_select "[data-place=other]", text: /其他/
  end
end
