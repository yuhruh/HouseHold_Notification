require "test_helper"

# On a short computer window the pinned top of Supplies › All leaves too little room under a row, so
# "Which one did you use?" opens as a dialog in the middle of the window over a dimmed page (dropdown#fit)
class SupplyUsedMenuCenteredTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 720 ]

  setup do
    @home = households(:home)
    @wipes = @home.supplies.create!(name: "Floor wipes", kind: "other", unit: "pack", level: 0)
    [ "Brand A wipes", "Brand B wipes", "Brand C wipes" ].each do |product_name|
      Supplies::LogPurchase.call(@wipes.reload, { quantity: 2, total_price: 150, purchased_on: @home.today, product_name: }, user: users(:alex))
    end
  end

  test "the menu opens in the middle, all of it in sight, and closes from the dim or ✕" do
    sign_in
    visit household_supplies_path(@home, tab: "all")
    row = find("##{ActionView::RecordIdentifier.dom_id(@wipes, :row)}")

    row.find("summary", text: /Used 1/).click
    details = row.find("details[data-centered]")
    card = row.find("[data-controller=used-amount]")
    sleep 0.3
    assert_selector "p", text: "Floor wipes", visible: true
    box = page.evaluate_script("(b => ({top: b.top, bottom: b.bottom}))(arguments[0].getBoundingClientRect())", card)
    assert_operator box["top"], :>=, 0
    assert_operator box["bottom"], :<=, page.evaluate_script("window.innerHeight")
    [ "Brand A wipes", "Brand B wipes", "Brand C wipes" ].each do |brand|
      line = card.find("button", text: brand)
      top = page.evaluate_script("arguments[0].getBoundingClientRect().top", line)
      assert_equal line.native, page.evaluate_script("document.elementFromPoint(arguments[0].getBoundingClientRect().left + 20, #{top + 10}).closest('button')", line).native, "#{brand} can be tapped"
    end

    # The chips end 12px above a line, and the brands start under it, also when the list scrolls
    pinned_top = card.find("[role=group]").find(:xpath, "ancestor::div[contains(@class, 'lg:sticky')]")
    gap = ->(a, b) { page.evaluate_script("arguments[1].getBoundingClientRect().top - arguments[0].getBoundingClientRect().bottom", a, b) }
    chips = card.find("[role=group]")
    assert_operator gap.call(chips, card.find("button", text: "Brand A wipes")), :>=, 18, "room between the chips and the first brand"
    assert_operator page.evaluate_script("arguments[0].getBoundingClientRect().bottom - arguments[1].getBoundingClientRect().bottom", pinned_top, chips), :>=, 12
    page.execute_script("arguments[0].scrollTop = 40", card)
    assert_operator page.evaluate_script("arguments[0].getBoundingClientRect().bottom - arguments[1].getBoundingClientRect().bottom", pinned_top, chips), :>=, 12, "still 12px of white under the chips"

    # A click on the dim closes it
    page.driver.browser.action.move_to_location(20, 400).click.perform
    assert_no_selector "details[data-centered]"
    assert_not details.matches_css?("[open]", wait: 0)

    # ✕ closes it too, and a pick brings it back open, still in the middle
    row.find("summary", text: /Used 1/).click
    row.find("details[data-centered]")
    card.find("button", text: "Brand A wipes").click
    assert_text "✓ Used 1 just now"
    assert_selector "details[data-centered][open]"
    find("details[data-centered] button[aria-label='Close']").click
    assert_no_selector "details[open]"
  end

  private
    def sign_in
      visit new_session_path
      find("input[type=email]").set("alex@example.com")
      find("input[type=password]").set("password123")
      find("form[action='#{session_path}'] [type=submit]", match: :first).click
      assert_no_selector "input[type=password]", wait: 10
    end
end
