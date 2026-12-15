require "test_helper"

# Tips on a 390×664 phone: the first time on Bills, one tip points at New by itself; Got it saves it on
# the account, so it doesn't come back. The ? in the header walks the page's tips (1 of 2, Next, Got it).
# New opens Bill and Supply as two cards, with a first-time note. TIP_SHOTS=dir saves screenshots
class TipsTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 900 ]

  setup do
    @home = households(:home)
    Categories::Seed.call(@home)
    @alex = users(:alex)
    @alex.update!(seen_tips: [])
  end

  # Got it and tapping outside save in the background: wait for the save before reading the account
  def assert_tip_saved(key)
    page.document.synchronize(5) { @alex.reload.seen_tips.include?(key) or raise Capybara::ExpectationNotMet, "#{key} not saved yet" }
  end

  def sign_in
    visit new_session_path
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 664, deviceScaleFactor: 2, mobile: true)
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  def shot(name)
    return unless (dir = ENV["TIP_SHOTS"])
    sleep 0.3
    page.save_screenshot(File.join(dir, "#{name}.png"))
  end

  def bubble = find("[data-tip-bubble]")

  test "first time: one tip at New, by itself; Got it saves it; ? walks the page's tips; New shows two cards" do
    @home.records.create!(record_type: "expense", category: @home.categories.find_by!(name_zh: "水費"), period: Period.parse(2026, "10月-11月"),
                          due_on: Date.current + 3, amount_required: 550)
    sign_in
    visit household_pending_path(@home)
    assert_selector "[data-tip-bubble]", text: "Add a bill here", wait: 5
    assert_no_selector "[data-tip-step]", text: /of/ # one tip, no "1 of 2"
    ring = evaluate_script("document.querySelector('[data-tip-ring]').getBoundingClientRect().toJSON()")
    new_tab = evaluate_script("document.querySelector('#tab-bar [data-tip=new]').getBoundingClientRect().toJSON()")
    assert_in_delta new_tab["left"] - 6, ring["left"], 1, "the ring hugs the tab bar's New"
    assert_operator bubble.evaluate_script("this.getBoundingClientRect().bottom"), :<, new_tab["top"], "the bubble sits above New"
    shot "1-first-time-new"
    click_on "Got it"
    assert_no_selector "[data-tip-bubble]"
    assert_tip_saved "new"
    assert_equal %w[new], @alex.seen_tips

    visit household_pending_path(@home)
    sleep 1
    assert_no_selector "[data-tip-bubble]" # seen: not by itself again

    # The tooltip shows on hover where the browser has a mouse (Tailwind's hover needs (hover: hover);
    # headless Chrome on Linux reports none), and on keyboard focus everywhere
    tips = find("header button[aria-label='Tips for this page']")
    evaluate_script("matchMedia('(hover: hover)').matches") ? tips.hover : execute_script("arguments[0].focus()", tips)
    assert_selector "header [role=tooltip]", text: "Tips", visible: true
    shot "2-hover-tips"
    find("header button[aria-label='Tips for this page']").click
    assert_selector "[data-tip-bubble]", text: "Bills to pay"
    assert_selector "[data-tip-step]", text: "1 of 2"
    shot "3-replay-1-of-2"
    click_on "Next"
    assert_selector "[data-tip-bubble]", text: "Add a bill here"
    assert_selector "[data-tip-step]", text: "2 of 2"
    click_on "Got it"
    assert_no_selector "[data-tip-bubble]"

    find("#tab-bar button[data-action='menu#open']").click
    assert_selector "dialog[open] h2", text: "What do you want to add?"
    assert_selector "dialog[open] [data-tip-note]", text: "Two kinds of things"
    shot "4-new-sheet"
    within("dialog[open]") { click_on "Got it" }
    assert_no_selector "dialog[open] [data-tip-note]"
    assert_tip_saved "new_sheet"
    within("dialog[open]") { find("[data-new-card=record]").click }
    assert_current_path new_household_record_path(@home)
  end

  test "first time on Supplies: Used 1; on an empty Bills page, the hint" do
    @alex.update!(seen_tips: %w[new new_sheet])
    supply = @home.supplies.create!(name: "Tissues", kind: "toiletries", unit: "pack", level: 3)
    sign_in
    visit household_supplies_path(@home, tab: "all")
    assert_selector "[data-tip-bubble]", text: "Used one up?", wait: 5
    shot "5-supplies-used-one"
    find("[data-tip-shade]").click(x: 20, y: 120) # tapping outside closes it, and it's seen
    assert_no_selector "[data-tip-bubble]"
    # Closing it saves in the background: wait for the save before reading the account
    assert_tip_saved "used_one"
    assert supply

    visit household_pending_path(@home)
    assert_selector "[data-empty-hint]", text: "No bills yet"
    shot "6-empty-bills"
  end
end
