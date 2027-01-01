require "test_helper"

class PagesTest < ActionDispatch::IntegrationTest
  test "home page is public" do
    get root_path
    assert_response :success
    assert_select "a[href=?]", privacy_path
    assert_select "a[href=?]", guide_path
    assert_select "[data-controller=install] button[hidden]"
  end

  test "the home page has one Install the App card for every phone, hidden in the installed app" do
    get root_path
    assert_select "section.standalone\\:hidden[aria-labelledby=install_heading]" do
      assert_select "h2", /安裝 App/
      assert_select "li.bg-amber-50", /Android/ do
        assert_select "[data-controller=install] button[hidden][data-install-target=button]"
      end
      assert_select "li.bg-sky-50", /iPhone \/ iPad/
    end
  end

  # H1 (Jan 1): visitors left in seconds; the page said "for invited members only" and had no way in
  test "home: what it does, Try the demo, three screens in the page's language, no “invited only”" do
    get root_path
    assert_select "h1", "帳單、花費和日用品，全家一起管"
    assert_select "form[action=?][data-testid=try-demo] button", try_demo_path, text: /試用示範帳號，不用註冊/
    assert_select "img[src*='home/bills-zh-TW'][alt^='首頁']"
    assert_select "img[src*='home/spending-zh-TW']"
    assert_select "img[src*='home/supplies-zh-TW']"
    assert_no_match "僅限受邀", response.body

    get root_path(lang: "en")
    assert_select "h1", "Bills, spending and supplies, for the whole home"
    assert_select "img[src*='home/supplies-en'][alt^='Supplies']"
    get root_path
    assert_select "h1", "帳單、花費和日用品，全家一起管", "?lang= is for that page only"
  end

  test "link preview: title, description and a picture in the page's language; none once signed in" do
    get root_path(lang: "en", utm_source: "linkedin")
    assert_select "title", "Household Tracker: bills, spending and supplies for the whole home"
    assert_select "meta[name=description][content^='Shared bills with reminders']"
    assert_select "meta[property='og:title'][content='Household Tracker: bills, spending and supplies for the whole home']"
    assert_select "meta[property='og:image'][content^='http://www.example.com/assets/og-en']"
    assert_select "meta[property='og:url'][content='http://www.example.com/']", { count: 1 }, "no utm_ in the shared address"
    assert_select "meta[property='og:locale'][content=en_US]"
    assert_select "meta[name='twitter:card'][content=summary_large_image]"
    assert_select "link[rel=alternate][hreflang=zh-TW][href='http://www.example.com/?lang=zh-TW']"

    get features_path
    assert_select "meta[property='og:image'][content*='og-zh-TW']"
    assert_select "meta[property='og:title'][content=?]", "功能介紹 · Household Tracker"

    sign_in_as users(:alex)
    get household_path(households(:home))
    assert_select "meta[property='og:title']", count: 0
  end

  test "Try the demo signs in to the demo account in one tap and marks the journey; none set up: says so" do
    post try_demo_path
    assert_redirected_to root_path
    assert_equal "示範帳號目前無法使用，請稍後再試。", flash[:alert]

    demo = User.create!(demo: true, email_address: "demo@example.com", email_confirmed_at: Time.current, display_name: "Demo",
      password: "password123", password_confirmation: "password123", time_zone: User::DEFAULT_TIME_ZONE)
    chrome = { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36" }
    get root_path, headers: chrome
    post try_demo_path, headers: chrome
    assert_redirected_to root_path
    assert_equal demo, Session.order(:id).last.user
    assert SignupJourney.sole.demo_at, "the funnel's Tried the demo"

    users(:alex).update!(email_address: "someone@example.com")
    demo.update!(demo: false)
    delete session_path
    post try_demo_path
    assert_equal "示範帳號目前無法使用，請稍後再試。", flash[:alert], "only an account marked demo"
  end

  test "sitemap lists the public pages in both languages; robots.txt points to it" do
    get sitemap_path
    assert_response :success
    assert_equal "application/xml", response.media_type
    xml = Nokogiri::XML(response.body)
    locs = xml.xpath("//xmlns:loc").map(&:text)
    assert_equal %w[/ /features /guide /privacy /registration/new /session/new], locs.map { URI(it).path }
    assert_equal "http://www.example.com/features?lang=en", xml.at_xpath("//s:url[2]/xhtml:link[@hreflang='en']", "s" => "http://www.sitemaps.org/schemas/sitemap/0.9", "xhtml" => "http://www.w3.org/1999/xhtml")["href"]
    assert_equal 0, PageVisit.count
    assert_match %r{^Sitemap: https://household-tracker.up.railway.app/sitemap.xml$}, File.read(Rails.root.join("public/robots.txt"))
  end

  test "privacy policy is public and covers Google user data" do
    get privacy_path
    assert_response :success
    assert_match "Limited Use", response.body
  end
end
