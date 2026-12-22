require "test_helper"

# Supplies › All from 1024 to 1279px: the buttons' fixed column leaves the item little room, so there's no
# Last bought column (the store and price per unit are a line under the status) and a long category ends in "…"
# instead of running into Left, over its bar
class SupplyRowFitTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1100, 900 ]

  setup do
    @home = households(:home)
    category = @home.supply_categories.create!(name_en: "Laundry Detergent and Fabric Care", name_zh: "洗衣精和衣物柔軟精", position: 99)
    @soap = @home.supplies.create!(name: "Laundry Detergent", kind: "other", unit: "piece", level: 0, category:)
    Supplies::LogPurchase.call(@soap.reload, { quantity: 31, total_price: 180, purchased_on: @home.today, store: "Coupang" }, user: users(:alex))
  end

  test "the chip stays in its column and Last bought moves under the status" do
    sign_in
    visit household_supplies_path(@home, tab: "all")
    row = find("##{ActionView::RecordIdentifier.dom_id(@soap, :row)}")
    chip = row.find("span[title='Laundry Detergent and Fabric Care']")
    bar = row.find("[aria-hidden=true].rounded-full.bg-gray-200")
    right = ->(el) { page.evaluate_script("arguments[0].getBoundingClientRect().right", el) }
    left = ->(el) { page.evaluate_script("arguments[0].getBoundingClientRect().left", el) }
    assert_operator right.call(chip), :<, left.call(bar), "the chip ends before the bar starts"
    assert page.evaluate_script("arguments[0].scrollWidth > arguments[0].clientWidth", chip), "the long name ends in …"

    assert_selector "span", text: "Status · last bought"
    assert_no_selector "span", text: /\ALast bought\z/
    assert row.has_text?("Coupang · NT$5.8/piece")
    assert row.has_no_text?("NT$180 for 31")

    page.driver.browser.manage.window.resize_to(1400, 900)
    assert_selector "span", text: /\ALast bought\z/
    assert row.has_text?("NT$180 for 31")
    assert_no_selector "span", text: "Status · last bought"
  ensure
    page.driver.browser.manage.window.resize_to(1100, 900)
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
