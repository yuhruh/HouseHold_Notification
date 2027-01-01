require "test_helper"

# On a computer, an All row's Used menu shows whole (dropdown#fit): under its row when there's room for all
# of it, else in the middle of the window, so its pinned Save never sits over the number (as it once did
# with 4 products and the row low in the window). The page never scrolls the row under the pinned filters
# (a short window: supply_used_menu_centered_test)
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

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  def number_in_sight(card)
    input = card.find("input[name=amount]")
    assert_equal input.native, page.evaluate_script("(b => document.elementFromPoint(b.left + b.width / 2, b.top + b.height / 2))(arguments[0].getBoundingClientRect())", input).native,
                 "the number is in sight, not under Save"
    save = card.find("button[type=submit]")
    assert_equal save.native, page.evaluate_script("(b => document.elementFromPoint(b.left + b.width / 2, b.top + b.height / 2).closest('button'))(arguments[0].getBoundingClientRect())", save).native
    assert_not page.evaluate_script("arguments[0].scrollHeight > arguments[0].clientHeight + 1", card), "all of it shows: nothing to scroll inside"
  end

  test "4 products: the whole menu shows, with the number in sight above Save" do
    sign_in
    visit household_supplies_path(@home, tab: "all")
    row = find("##{ActionView::RecordIdentifier.dom_id(@ciao, :row)}")
    row.find("summary", text: /Used 1/).click
    assert row.find("p", text: /Which one did you use\?/).visible?
    sleep 0.3
    card = row.find("[data-controller=used-pick]")
    bottom = page.evaluate_script("arguments[0].getBoundingClientRect().bottom", card)
    floor = page.evaluate_script("document.getElementById('tab-bar').getBoundingClientRect().top")
    assert_operator bottom, :<=, floor - 15, "the menu ends above the tab bar"
    pinned = page.evaluate_script("document.querySelector('[data-pinned]').getBoundingClientRect().bottom")
    assert_operator page.evaluate_script("arguments[0].getBoundingClientRect().top", row), :>=, pinned - 1, "the row stays under the pinned bar"
    number_in_sight(card)
  end

  test "one product: the menu opens under its row" do
    paper = @home.supplies.create!(name: "Aaa paper", unit: "roll", level: 6, level_at: Time.current)
    Supplies::RecordCount.call(paper, 6, user: users(:alex))
    sign_in
    visit household_supplies_path(@home, tab: "all")
    row = find("##{ActionView::RecordIdentifier.dom_id(paper, :row)}")
    before = page.evaluate_script("window.scrollY")
    row.find("summary", text: /Used 1/).click
    sleep 0.3
    card = row.find("[data-controller=used-pick]")
    assert_no_selector "details[data-centered]"
    assert_equal before, page.evaluate_script("window.scrollY"), "the page didn't scroll"
    assert_operator page.evaluate_script("arguments[0].getBoundingClientRect().top", card), :>=,
                    page.evaluate_script("arguments[0].getBoundingClientRect().top", row.find("summary", text: /Used 1/)), "under the row's button"
    number_in_sight(card)
  end
end
