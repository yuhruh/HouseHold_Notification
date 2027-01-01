require "test_helper"

# The Used menu's "When? Today · Yesterday · Other day…" (used-pick, Supplies::UsedDay): Save names the day,
# Other day… shows a day field, and a day before the last count shows a red line with Save off
class SupplyUsedDayTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["USED_DAY_SHOTS"]

  setup { page.current_window.resize_to(390, 844) }

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  test "phone: Yesterday and Other day… name the day on Save; a day before the last count is stopped" do
    home = households(:home)
    today = Time.use_zone(users(:alex).time_zone.presence || User::DEFAULT_TIME_ZONE) { Date.current }
    counted = today - 10
    drink = home.supplies.create!(name: "Calpis 500ml", unit: "bottle", level: 12, level_at: 10.days.ago, guess_days_per_unit: 1)
    travel_to(10.days.ago) { Supplies::RecordCount.call(drink, 12, user: users(:alex)) }
    row = "#row_supply_#{drink.id}"
    sign_in

    visit household_supplies_path(home, tab: "all")
    find("summary[aria-label='Used 1 bottle: Calpis 500ml']").click
    within("#{row} details[open]") do
      assert_selector "p", text: "When?"
      assert_selector "input[name=when][value=today]:checked", visible: :all
      assert_selector "button[type=submit]", exact_text: "Save: used 1 bottle"
      assert_no_selector "input[name=day]"
      shot "1-today"

      find("label", text: "Yesterday").click
      assert_selector "button[type=submit]", exact_text: "Save: used 1 bottle yesterday"
      shot "2-yesterday"

      find("label", text: "Other day…").click
      assert_selector "input[name=day]"
      find("input[name=day]").set(counted - 1)
      assert_selector "[role=alert]", text: "Pick #{counted.strftime('%b %d')} or later: you counted it on #{counted.strftime('%b %d')}."
      assert_selector "button[type=submit][disabled]", exact_text: "Save"
      shot "3-too-early"

      find("input[name=day]").set(today - 3)
      assert_no_selector "[role=alert]", text: "Pick"
      day = (today - 3).strftime("%b %-d")
      assert_selector "button[type=submit]:not([disabled])", exact_text: "Save: used 1 bottle on #{day}"
      find("button[type=submit]", text: "Save: used 1 bottle on").send_keys(:enter)
    end
    assert_selector "#{row} [role=status]", text: "#{(today - 3).strftime('%b %d')}: Used 1", wait: 5
    shot "4-saved"
    assert_equal 11, drink.reload.level
    assert_equal today - 3, drink.counts.order(:id).last.counted_at.in_time_zone(users(:alex).time_zone.presence || User::DEFAULT_TIME_ZONE).to_date
  end
end
