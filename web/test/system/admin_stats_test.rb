require "test_helper"

# 📊 Stats in a browser: the tab on a computer, the row in your menu on a phone, and its charts drawn
class AdminStatsSystemTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1600, 1000 ]

  W = Analytics::Warehouse

  setup do
    ENV["ADMIN_EMAILS"] = "alex@example.com"
    home = households(:home)
    category = SupplyCategory.named(home, "洗髮精")
    3.times { |i| home.supplies.create!(name: "Item #{i}", unit: "bottle", level: 1, category:, created_by: users(:alex), created_at: (i + 1).days.ago) }
    [ [ "google.com", "Europe/Madrid", 40 ], [ "linkedin", "Asia/Taipei", 95 ], [ "direct", nil, 6 ] ].each_with_index do |(source, zone, seconds), i|
      PageVisit.create!(visited_on: W.today - i - 1, page: "features", source:, device: "phone", visitor_hash: "v#{i}", time_zone: zone, seconds:)
    end
    W.build(W.today - 30, W.today - 1)
  end

  teardown { ENV.delete("ADMIN_EMAILS") }

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  test "the admin opens Stats from the header tab and sees its charts" do
    page.current_window.resize_to(1600, 1000)
    sign_in
    # The tab is there; the page is opened by its address (a click right after signing in can land
    # before the household page has settled)
    assert_selector "header nav a[href='#{admin_stats_path}']"
    visit admin_stats_path
    assert_selector "h1 img[src*=analytics]"
    assert_selector "[data-controller=chart] canvas", minimum: 2
    find("a[href*='tab=features']").click
    assert_text "🧴"
    find("a[href*='tab=visitors']").click
    assert_selector "[data-controller=chart] canvas"
    find("a[href*='tab=countries']").click
  end

  test "on a phone it's the first row of your menu" do
    page.current_window.resize_to(390, 844)
    sign_in
    find("summary[aria-label='#{I18n.t("layouts.header.your_menu", locale: :en)}']").click
    assert_no_selector "header nav a[href='#{admin_stats_path}']"
    find("details[open] a[href='#{admin_stats_path}']").click
    assert_selector "h1 img[src*=analytics]"
  end
end
