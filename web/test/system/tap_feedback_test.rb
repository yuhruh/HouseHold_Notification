require "test_helper"

# Taps answer at once even when the server is far away (Taiwan ⇄ US East is ~0.3-0.5 s a round trip),
# and a new version never reloads the page in your face
class TapFeedbackTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 900 ]

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  def cdp(command, **args) = page.driver.browser.execute_cdp(command, **args)

  # Every request waits `latency` ms more, or fails when offline
  def network(latency: 0, offline: false)
    cdp("Network.enable")
    cdp("Network.emulateNetworkConditions", offline:, latency:, downloadThroughput: -1, uploadThroughput: -1)
  end

  def paper
    @paper ||= households(:home).supplies.create!(name: "Toilet paper", unit: "pack", level: 8, level_at: Time.current, guess_days_per_unit: 12).tap do
      Supplies::RecordCount.call(it, 8, user: users(:alex))
    end
  end

  setup { paper }
  teardown do
    network rescue nil
    cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: @newer) if @newer
  end

  test "✓ Save turns into Saving… with both buttons off until the answer, and the line stays" do
    row = "#row_supply_#{paper.id}"
    sign_in
    visit household_supplies_path(households(:home), tab: "all")
    find("button[aria-label='Used 1 pack: Toilet paper']").click
    network(latency: 1500)
    within(row) { click_on "✓ Save" }

    within(row) do
      assert_selector "[data-used-ask-target=panel]:not([hidden]) button[aria-busy=true][disabled]", text: "Saving…", wait: 0.3
      assert_selector "button[aria-label=Cancel][disabled]"
      assert_no_selector "button", text: "Used 1 pack", visible: true # the old buttons don't come back while it waits
    end
    assert_selector "#{row}[data-used-flash] [role=status]", text: "Used 1 · 8 → 7 packs left", wait: 10
    assert_no_selector "#{row} button[aria-busy]"
    assert_equal 7, paper.reload.level
  end

  test "Saving fails (offline): the line stays, ✓ Save is back on and says it couldn't save" do
    row = "#row_supply_#{paper.id}"
    sign_in
    visit household_supplies_path(households(:home), tab: "all")
    find("button[aria-label='Used 1 pack: Toilet paper']").click
    network(offline: true)
    within(row) { click_on "✓ Save" }

    within(row) do
      assert_selector "button[data-used-ask-target=yes]:not([disabled])", text: "Couldn't save · Try again", wait: 10
      assert_selector "button[aria-label=Cancel]:not([disabled])"
    end
    network
    within(row) { click_on "Couldn't save · Try again" }
    assert_selector "#{row} [role=status]", text: "Used 1 · 8 → 7 packs left", wait: 10
    assert_equal 7, paper.reload.level
  end

  # /version answers with a newer build than the page was made with (a deploy since it loaded)
  def newer_build_on_server
    @newer = cdp("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)["identifier"]
      const realFetch = window.fetch
      window.fetch = async (...args) => {
        const response = await realFetch(...args)
        if (!String(args[0]).includes("/version")) return response
        const data = await response.clone().json()
        return new Response(JSON.stringify({ ...data, build: "a-newer-build" }), { headers: { "Content-Type": "application/json" } })
      }
    JS
  end

  def mark_page = execute_script("window.sameLoad = true")
  def same_page_load? = evaluate_script("window.sameLoad === true")

  test "A newer version doesn't reload the open page; the next page you go to loads it in full" do
    sign_in
    newer_build_on_server # after signing in, so the sign-in's own page change is the old version
    visit household_supplies_path(households(:home), tab: "all")
    mark_page
    sleep 1.5 # the check on load has had its answer
    assert same_page_load?, "no reload when the app opens"

    click_on "Bills"
    assert_current_path(%r{/pending}, wait: 10)
    assert_not same_page_load?, "the next page loads in full, with the new version"
  end

  test "A newer version: the page reloads while you're away from the app, not while you're on it" do
    sign_in
    newer_build_on_server # after signing in, so the sign-in's own page change is the old version
    visit household_supplies_path(households(:home), tab: "all")
    mark_page
    sleep 1.5
    assert same_page_load?

    execute_script(<<~JS)
      Object.defineProperty(document, "visibilityState", { configurable: true, get: () => "hidden" })
      document.dispatchEvent(new Event("visibilitychange"))
    JS
    assert_selector "#row_supply_#{paper.id}", wait: 10
    sleep 1
    assert_not same_page_load?, "it reloaded while hidden"
  end
end
