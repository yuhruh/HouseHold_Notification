require "test_helper"

# On a computer, an All row's "Which one did you use?" stays under its row and fits the window,
# scrolling inside, instead of scrolling the page under the pinned filters (dropdown#fit), when at least
# 300px are left under the row (less: supply_used_menu_centered_test)
class SupplyUsedMenuFitTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 1050 ]

  setup do
    @home = households(:home)
    @ciao = @home.supplies.create!(name: "Ciao", kind: "other", unit: "pack", level: 0)
    [ "CIAO 日本 貓零食 啾嚕 肉泥 雞肉 + 日本蟹肉 56g", "INABA CIAO 啾嚕 貓零食 肉泥 鰹魚 + 鰹魚高湯 14g*4入 56g SC-178",
      "INABA CIAO 啾嚕 貓零食 肉泥 鮪魚 + 奢華鮭魚 56g SC-143", "CIAO 日本 啾嚕 貓零食 營養肉泥 鮪魚 + 雞肉綜合口味 560g SC-424" ].each do |product_name|
      Supplies::LogPurchase.call(@ciao.reload, { quantity: 5, total_price: 150, purchased_on: @home.today, product_name: }, user: users(:alex))
    end
  end

  test "the menu ends at the window's edge and the page doesn't move" do
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10

    visit household_supplies_path(@home, tab: "all")
    row = find("##{ActionView::RecordIdentifier.dom_id(@ciao, :row)}")
    before = page.evaluate_script("window.scrollY")
    row.find("summary", text: /Used 1/).click
    question = row.find("p", text: /Which one did you use\?/)
    sleep 0.3
    card = row.find("[data-controller=used-amount]")
    assert_equal before, page.evaluate_script("window.scrollY"), "the page didn't scroll"
    bottom = page.evaluate_script("arguments[0].getBoundingClientRect().bottom", card)
    floor = page.evaluate_script("document.getElementById('tab-bar').getBoundingClientRect().top")
    assert_operator bottom, :<=, floor - 15, "the menu ends above the tab bar"
    pinned = page.evaluate_script("document.querySelector('[data-pinned]').getBoundingClientRect().bottom")
    assert_operator page.evaluate_script("arguments[0].getBoundingClientRect().top", row), :>=, pinned - 1, "the row stays under the pinned bar, in sight"
    assert page.evaluate_script("arguments[0].scrollHeight > arguments[0].clientHeight", card), "the products scroll inside"

    # Scrolled inside, the question and 1 · 2 · 3 stay on top
    page.execute_script("arguments[0].scrollTop = arguments[0].scrollHeight", card)
    card_top = page.evaluate_script("arguments[0].getBoundingClientRect().top", card)
    # (the question's row, tall enough for Done beside it after a pick)
    assert_in_delta card_top, page.evaluate_script("arguments[0].closest('.min-h-9').getBoundingClientRect().top", question), 30
  end
end
