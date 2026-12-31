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
    card = row.find("[data-controller=used-pick]")
    sleep 0.3
    assert_selector "p", text: "Floor wipes", visible: true
    box = page.evaluate_script("(b => ({top: b.top, bottom: b.bottom}))(arguments[0].getBoundingClientRect())", card)
    assert_operator box["top"], :>=, 0
    assert_operator box["bottom"], :<=, page.evaluate_script("window.innerHeight")
    [ "Brand A wipes", "Brand B wipes", "Brand C wipes" ].each do |brand|
      line = card.find("label", text: brand)
      top = page.evaluate_script("arguments[0].getBoundingClientRect().top", line)
      assert_equal line.native, page.evaluate_script("document.elementFromPoint(arguments[0].getBoundingClientRect().left + 20, #{top + 10}).closest('label')", line).native, "#{brand} can be tapped"
    end
    save = card.find("button[type=submit]")
    assert_operator page.evaluate_script("arguments[0].getBoundingClientRect().bottom", save), :<=, box["bottom"], "Save is in sight"

    # A click on the dim closes it
    page.driver.browser.action.move_to_location(20, 400).click.perform
    assert_no_selector "details[data-centered]"
    assert_not details.matches_css?("[open]", wait: 0)

    # ✕ closes it too
    row.find("summary", text: /Used 1/).click
    find("details[data-centered] button[aria-label='Cancel']").click
    assert_no_selector "details[open]"

    # Save closes it, and the ✓ line shows on the row
    row.find("summary", text: /Used 1/).click
    row.find("details[data-centered] label", text: "Brand B wipes").click
    row.find("details[data-centered] button[type=submit]", text: "Save: used 1 pack").click
    assert_no_selector "details[open]"
    assert_selector "##{ActionView::RecordIdentifier.dom_id(@wipes, :row)} [data-controller=used-line]", text: "Used 1 Brand B wipes", wait: 5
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
