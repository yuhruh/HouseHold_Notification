require "test_helper"

# Switching days on Spending, on the phone from the user's recording (360 × 733) and on a computer: a tap
# on a date shows that day at once, with no request, under the calendar (a short sheet sized to the
# screen left) or beside it; nothing lies over the dates, so the next date is one tap away; Back leaves
# Spending instead of stepping through the days looked at
class SpendingDaySwitchTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 360, 733 ]

  SHOTS = ENV["SPENDING_SHOTS"]

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  # The recording's phone: 360 × 733 CSS px, touch. A headless window can't be narrower than ~500 px, so
  # the screen is emulated
  def phone!
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 360, height: 733, deviceScaleFactor: 2, mobile: true)
  end

  setup do
    page.current_window.resize_to(390, 844)
    @home = households(:home)
    @alex = users(:alex)
    SpendingKind.seed_for(@alex, @home)
    kinds = @home.spending_kinds.where(user: @alex).index_by(&:name_zh)
    # Last month, shaped like the recording: most days a lunch or two, a few days empty, one busy day
    @month = @home.today.prev_month.beginning_of_month
    @month.all_month.each do |day|
      next if [ 17, 20, 24 ].include?(day.day)
      @home.spendings.create!(user: @alex, kind: kinds["餐飲"], spent_on: day, amount: 120 + day.day * 7, note: "午餐")
    end
    @busy = @month.change(day: 2)
    [ [ 6_840, "交通", "高鐵" ], [ 798, "購物", "貓砂" ], [ 580, "購物", "罐頭" ], [ 832, "購物", "飼料" ] ].each do |amount, kind, note|
      @home.spendings.create!(user: @alex, kind: kinds[kind], spent_on: @busy, amount:, note:)
    end
  end

  teardown do
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.current_window.resize_to(390, 844)
  end

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  def day(n) = @month.change(day: n)
  def tap_day(n) = find("[data-spending-calendar] a[data-spending-day='#{day(n).iso8601}']").click

  # Requests for a Spending day since the page loaded (a switch should make none)
  def day_requests
    page.evaluate_script(%(performance.getEntriesByType("resource").filter(e => /spending\\?.*day=/.test(e.name)).length))
  end

  # Where things sit on the screen once a day is open
  def layout
    page.evaluate_script(<<~JS)
      (() => {
        const panel = [...document.querySelectorAll("section[data-spending-day]")].find(p => p.offsetParent)
        const header = document.querySelector("header").getBoundingClientRect().bottom
        const tabs = document.getElementById("tab-bar").getBoundingClientRect().top
        const cells = [...document.querySelectorAll("[data-spending-calendar] a[data-spending-day]")]
        const covered = cells.filter(a => {
          const r = a.getBoundingClientRect()
          const hit = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2)
          return !hit || hit.closest("a[data-spending-day]") !== a
        }).map(a => a.dataset.spendingDay)
        const p = panel.getBoundingClientRect(), list = panel.querySelector("ul")
        return { header, tabs, panelTop: p.top, panelBottom: p.bottom, covered,
                 calendarTop: document.querySelector("[data-spending-calendar]").getBoundingClientRect().top,
                 listScrolls: !!list && list.scrollHeight > list.clientHeight + 1,
                 rings: document.querySelectorAll("[data-spending-calendar] .ring-blue-600").length }
      })()
    JS
  end

  test "phone: one tap per date, at once, under the calendar, every date still tappable; Back leaves Spending" do
    sign_in
    phone!
    before = page.current_path
    visit household_spendings_path(@home, month: @month.strftime("%Y-%m"))
    # A month without today: no day until one is tapped
    assert_no_selector "section[data-spending-day]"
    page.execute_script("window.sameDocument = true")

    tap_day(17)
    assert_selector "section[data-spending-day='#{day(17).iso8601}']", text: I18n.t("spendings.index.nothing_on_day", locale: :en)
    assert_current_path(/day=#{day(17).iso8601}/)
    sleep 0.6 # the glide
    at = layout
    assert_operator at["calendarTop"], :>=, at["header"], "the calendar glides up to just under the top bar, not under it"
    assert_operator at["panelBottom"], :<=, at["tabs"] + 1, "the sheet fits above the tabs"
    assert_operator at["panelTop"], :>, at["calendarTop"]
    assert_empty at["covered"], "nothing lies over a date"
    shot "switch-1-day17"

    tap_day(16)
    assert_selector "section[data-spending-day='#{day(16).iso8601}']", text: "午餐"
    assert_equal 1, layout["rings"]
    assert_current_path(/day=#{day(16).iso8601}/)
    shot "switch-2-day16"

    tap_day(2)
    assert_selector "section[data-spending-day='#{@busy.iso8601}']", text: "高鐵"
    at = layout
    assert at["listScrolls"], "a busy day's rows scroll inside the sheet"
    assert_operator at["panelBottom"], :<=, at["tabs"] + 1
    assert_empty at["covered"]
    shot "switch-3-busy"

    assert_equal 0, day_requests, "switching days never asks the server"
    assert page.evaluate_script("window.sameDocument"), "the page stayed in place"

    page.go_back
    assert_current_path before
  end

  test "a link with ?day= opens that day; a computer's side card switches at once too" do
    sign_in
    visit household_spendings_path(@home, month: @month.strftime("%Y-%m"), day: day(3).iso8601)
    assert_selector "section[data-spending-day='#{day(3).iso8601}']", text: "午餐"
    assert_selector "[data-spending-calendar] a[data-spending-day='#{day(3).iso8601}'].ring-blue-600"

    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.current_window.resize_to(1280, 900)
    visit household_spendings_path(@home, month: @month.strftime("%Y-%m"))
    tap_day(5)
    assert_selector "aside section[data-spending-day='#{day(5).iso8601}']", text: "午餐"
    tap_day(2)
    assert_selector "aside section[data-spending-day='#{@busy.iso8601}']", text: "高鐵"
    # Add spending follows the day picked
    assert_selector "a[data-spending-add][href*='day=#{@busy.iso8601}']"
    assert_equal 0, day_requests
    shot "switch-computer"
  end
end
