require "test_helper"

# Archive without opening Edit item: an item that's out asks "Not buying this again?" on its page, and
# Supplies › All's "out a while" card archives several at once (tidy-pick keeps its count and button in step)
class SupplyTidyTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["TIDY_SHOTS"]

  setup { page.current_window.resize_to(390, 844) }

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  # Ran out `days` days ago: 4 left at 1 every 3 days, counted 12 days before that
  def out_item(name, days)
    households(:home).supplies.create!(name:, unit: "bottle", level: 4, level_at: (days + 12).days.ago, guess_days_per_unit: 3)
  end

  test "phone: untick one, Archive 2, then Undo puts them back" do
    home = households(:home)
    out_item("Oat milk 1L", 40)
    out_item("Coke Zero 330ml", 30)
    lemon = out_item("Lemon tea 300ml", 22)
    out_item("Sparkling water", 3)
    sign_in

    visit household_supplies_path(home, tab: "all")
    card = "details[data-controller=tidy-pick]"
    assert_selector "#{card} summary", text: "3 items have been out a while"
    shot "1-card"
    find("#{card} summary").click
    assert_selector "#{card} button", text: "Archive 3"
    shot "2-open"
    find("label", text: "Lemon tea 300ml").click
    assert_selector "#{card} span", text: "2 picked"
    assert_selector "#{card} button", text: "Archive 2"
    find("#{card} button", text: "Archive 2").click

    assert_selector "#archived_line", text: "Archived 2 items · Kept 1 on the list"
    assert_no_selector card
    shot "3-line"
    assert_nil lemon.reload.archived_at
    click_on "Undo"
    assert_selector "#notice", text: "2 items are back on the list."
    assert_selector "#{card} summary", text: "3 items have been out a while"

    # Nothing ticked: Keep all
    find("#{card} summary").click
    all("#{card} input[type=checkbox]").each(&:click)
    assert_selector "#{card} button", text: "Keep all 3"
  end

  test "phone: an item that's out asks Not buying this again? and archives from its page" do
    home = households(:home)
    tea = out_item("Lemon tea 300ml", 2)
    sign_in

    visit household_supply_path(home, tea)
    assert_selector "#forecast_supply_#{tea.id}", text: "Not buying this again?"
    shot "4-page"
    within("#forecast_supply_#{tea.id}") { click_on "Archive" }
    assert_selector "#archived_line", text: "Archived Lemon tea 300ml"
    assert tea.reload.archived_at
  end
end
