require "test_helper"

# Bills › All on a computer: the filters, totals and buttons are a panel on the list's left, so a laptop
# window shows many bills at once, and the column headings stay pinned while they scroll
class BillsAllListHeightSystemTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1351, 844 ]

  SHOTS = ENV["BILLS_SHOTS"]

  # Bills wholly between the column headings and the page links, and where the headings are
  VISIBLE = <<~JS.freeze
    (function() {
      const box = e => e.getBoundingClientRect();
      const heads = box(document.querySelector("[data-pinned] [aria-hidden=true].lg\\\\:grid"));
      const foot = box(document.querySelector("nav[aria-label='Pages']")).top;
      const rows = [...document.querySelectorAll("li[id^=record_]")].map(box);
      return { heads: Math.round(heads.top), rows: rows.filter(r => r.top >= heads.bottom - 1 && r.bottom <= foot).length }
    })()
  JS

  setup do
    # The browser is shared, so a test that shrank the window would leave the next one phone-sized
    page.current_window.resize_to(1351, 844)
    @home = households(:home)
    # Real-shaped bills, a long note that wraps, and enough bills for several pages
    seed_real_bills(@home, today: Time.zone.today)
    category = @home.categories.where(record_type: "maintenance").first
    @home.records.create!(record_type: "maintenance", category:, period: Period.parse(2026, "8月"), settled: true, amount_paid: 3200, paid_on: Date.new(2026, 8, 13),
                          details: "空氣清淨機 出風網兩片, PM2.5濾網1片, 活性碳濾網1片, 前置濾網2片")
    30.times do |i|
      on = Date.new(2026, 1, 5) + i * 7
      @home.records.create!(record_type: "expense", category: @home.categories.find_by!(name_zh: "水費"), period: Period.parse(2025, "#{i % 12 + 1}月"),
                            details: "bill #{i}", amount_required: 480 + i, amount_paid: 480 + i, paid_on: on, settled: true)
    end
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  test "a laptop window shows many bills, and the headings and panel stay while they scroll" do
    visit household_records_path(@home)
    assert_selector "li[id^=record_]", minimum: 10
    shot "open"
    before = page.evaluate_script(VISIBLE)
    assert_operator before["rows"], :>=, 7, "bills visible without scrolling"

    # The Back link scrolls away first; from there on the headings don't move
    page.execute_script("window.scrollTo(0, 100)")
    pinned = page.evaluate_script(VISIBLE)
    page.execute_script("window.scrollTo(0, 400)")
    shot "scrolled"
    after = page.evaluate_script(VISIBLE)
    assert_equal pinned["heads"], after["heads"], "the column headings stay pinned"
    assert_operator after["rows"], :>=, 7
    assert_link href: /format=csv|records\.csv/
    assert_equal 0, page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), "no sideways scrolling"
  end

  test "Filters opens over the list without moving it, and closes on Escape" do
    visit household_records_path(@home)
    before = page.evaluate_script(VISIBLE)
    find("summary", text: "Filters").click
    assert_selector "input[type=search]"
    shot "filters"
    assert_equal before["heads"], page.evaluate_script(VISIBLE)["heads"], "the list stays where it was"
    find("input[type=search]").send_keys(:escape)
    assert_no_selector "input[type=search]"
  end

  test "a search with no bills, and a small laptop" do
    visit household_records_path(@home, q: "nothing like this")
    assert_text "No records match these filters."
    shot "none"
    page.current_window.resize_to(1024, 768)
    visit household_records_path(@home)
    shot "1024"
    assert_equal 0, page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), "no sideways scrolling at 1024px"
    assert_operator page.evaluate_script(VISIBLE)["rows"], :>=, 5
    page.current_window.resize_to(390, 844)
    visit household_records_path(@home)
    find("summary", text: "Filters").click
    find("h1", match: :first).click
    assert_selector "input[type=search]" # a phone's Filters is part of the page: a tap elsewhere leaves it open
    shot "phone"
  end

  private

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)
end
