require "test_helper"

# The month's day cells at every width from a phone to a computer: a big day's amount stays inside
# its cell (no currency sign from 550px, the size following the cell), with a kind chosen too
class SpendingCalendarFitTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  WIDTHS = [ 390, 550, 600, 640, 720, 799, 880, 1024, 1180, 1280, 1440 ].freeze

  setup do
    @home = households(:home)
    @alex = users(:alex)
    SpendingKind.seed_for(@alex, @home)
    @food = @home.spending_kinds.find_by!(user: @alex, name_zh: "餐飲")
  end

  # A month of days up to the 28th on the server's clock (set after signing in, so the login cookie keeps
  # the real clock's expiry): early in a real month there was only day 1, without the 11,277 day
  def spend_a_month
    travel_to Time.zone.local(2026, 12, 28, 12)
    today = @home.today
    (1..today.day).each do |d|
      @home.spendings.create!(user: @alex, kind: @food, spent_on: today.change(day: d), amount: [ 11_277, 8_888, 2_345, 99_999, 123_456 ][d % 5])
    end
  end

  teardown { page.current_window.resize_to(390, 844) }

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  def spills
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-spending-calendar] [data-spending-amount]")].filter(b => {
        const cell = b.closest("a, span[aria-hidden]").getBoundingClientRect()
        const text = [...b.children].find(s => s.offsetParent)
        const r = text.getBoundingClientRect()
        return r.left < cell.left + 1 || r.right > cell.right - 1
      }).length
    JS
  end

  def amount_px = page.evaluate_script(<<~JS)
    parseFloat(getComputedStyle(document.querySelector("[data-spending-calendar] [data-spending-amount]")).fontSize)
  JS

  test "every width, with and without a kind chosen: amounts fit their cells" do
    sign_in
    spend_a_month
    [ household_spendings_path(@home), household_spendings_path(@home, kind: @food.id) ].each do |path|
      WIDTHS.each do |w|
        page.current_window.resize_to(w, 900)
        visit path
        assert_selector "[data-spending-calendar] [data-spending-amount]"
        assert_equal 0, spills, "#{w}px #{path}: amounts spill out of their cells"
        if w < 550
          assert_selector "[data-spending-calendar] [data-spending-amount]", text: "11.3k"
        else
          assert_selector "[data-spending-calendar] [data-spending-amount]", text: "11,277"
          assert_no_selector "[data-spending-calendar] [data-spending-amount]", text: "NT$"
          assert_includes 12.0..16.0, amount_px, "#{w}px: amount size"
        end
      end
    end
  end
end
