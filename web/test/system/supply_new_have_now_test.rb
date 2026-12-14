require "test_helper"

# New item's "How many do you have now?" (have_now_controller): empty at first, it follows "How many
# you bought" until something is typed in it
class SupplyNewHaveNowTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 900 ]

  test "have now follows how many were bought until the person types their own" do
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10

    visit new_household_supply_path(households(:home))
    level = find("input[name='supply[level]']")
    assert_equal "", level.value
    find("details summary", text: /already bought|已經買好/).click
    find("input[name='purchase[quantity]']").fill_in(with: "5")
    assert_equal "5", level.value
    assert_selector "[data-have-now-target=note]", visible: true

    level.fill_in(with: "3")
    assert_no_selector "[data-have-now-target=note]", visible: true
    find("input[name='purchase[quantity]']").fill_in(with: "6")
    assert_equal "3", level.value
  end
end
