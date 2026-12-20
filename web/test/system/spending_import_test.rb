require "test_helper"

# Import from another app on a phone: My spending's Import (beside Add) → how to make the backup → choose it → 1 Kinds
# → 2 Paid with → 3 Check (tick a possible repeat) → Import → My spending with the ✓ line → the same file
# again is stopped (a made-up CWMoney backup)
class SpendingImportTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["IMPORT_SHOTS"]

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "spend-#{name}.png")) if SHOTS)

  test "phone: choose the backup, match, check, import, undo hint and the same file again" do
    travel_to Time.zone.local(2026, 12, 20, 12)
    home = households(:home)
    alex = users(:alex)
    alex.update!(locale: "en")
    SpendingKind.seed_for(alex, home)
    food = home.spending_kinds.find_by!(user: alex, name_zh: "餐飲")
    home.spendings.create!(user: alex, kind: food, spent_on: Date.new(2026, 1, 5), amount: 120, note: "Bento")
    path = cwmoney_backup

    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10

    visit household_spendings_path(home)
    assert_selector "[data-spending-month-bar] a[data-spending-import-link]"
    assert_selector "[data-spending-month-bar] > a[data-spending-add]"
    shot "0-spending"
    find("a[data-spending-import-link]").click
    assert_text "make a backup"
    attach_file "file", path
    shot "1-choose"
    click_button "Choose backup file"

    assert_selector "[data-import-kind='3']", text: "寵物"
    shot "2-kinds"
    click_button "Next: Paid with"

    assert_selector "[data-foreign-account='3']"
    shot "3-paid-with"
    click_button "Next: Check"

    assert_selector "[data-count=to_import]", text: "9"
    within("[data-import-maybe]") { assert_text "Bento"; find("input[type=checkbox]").check }
    shot "4-check"
    click_button "Import 9 spendings"

    assert_selector "[data-spending-imported]", text: "10 spendings imported from CWMoney"
    assert_selector "[data-spending-imported] button", text: "Undo this import"
    shot "5-done"
    assert_equal 11, home.spendings.count

    visit new_household_spending_import_path(home)
    attach_file "file", path
    click_button "Choose backup file"
    assert_selector "[data-spending-import-already] [role=alert]", text: "This file was already imported"
    shot "6-same-file"
  end
end
