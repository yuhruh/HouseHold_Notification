require "test_helper"

# Receipt / invoice › Invoice PDF end to end: pdf.js (public/vendor) reads the PDF in the browser and only
# its text reaches the review screen
class SupplyReceiptTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 900 ]

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  test "an invoice PDF is read in the browser and its items listed for review" do
    home = households(:home)
    paper = home.supplies.create!(name: "Toilet paper", unit: "roll", level: 2, level_at: Time.current)
    sign_in
    visit scan_household_supplies_path(home, mode: "pdf")
    find("input[type=file][accept*=pdf]", visible: :all).attach_file(file_fixture("einvoice/acme_invoice.pdf"), make_visible: true)
    assert_selector "li", text: "acme_invoice.pdf", wait: 15
    assert_selector "li span", text: "Read ✓", wait: 15
    click_on "Review items ›"

    within "section#invoice_0" do
      assert_selector "input[name='invoices[0][store]'][value='ACME Store']"
      assert_selector "select[name='invoices[0][lines][0][choice]'] option[selected][value='#{paper.id}']"
      assert_selector "input[name='invoices[0][lines][0][quantity]'][value='2']"
      assert_selector "input[type=checkbox][name='invoices[0][lines][1][add]']:not(:checked)"
      assert_text "Adding 1 of 2 lines"

      # Unticked: the line greys out, its fields fold away, and the counts follow
      uncheck "invoices[0][lines][0][add]"
      assert_no_selector "select[name='invoices[0][lines][0][choice]']"
      assert_selector "li p", text: "Not added"
      assert_text "Adding 0 of 2 lines"
      click_on "Tick all"
      assert_text "Adding 2 of 2 lines"
      assert_selector "button", text: "Untick all"
      uncheck "invoices[0][lines][1][add]"
      assert_text "Adding 1 of 2 lines"
      # Only a made date on the pack: made + lasts works Expires out; typing a date of their own wins
      expires = find("input[name='invoices[0][lines][0][expires_on]']")
      click_on "made + lasts ›", match: :first
      box = find("[data-expiry-calc-box]:not([hidden])")
      page.execute_script("arguments[0].value = '2025-07-15'; arguments[0].dispatchEvent(new Event('input', { bubbles: true }))", box.find("input[type=date]"))
      box.fill_in "Lasts", with: "30"
      box.select "months"
      assert_equal "2028-01-15", expires.value
      page.save_screenshot(File.join(ENV["EXPIRY_SHOTS"], "4-invoice.png")) if ENV["EXPIRY_SHOTS"]
      expires.set(Date.new(2028, 1, 15))
    end
    click_on "Save 1 item"
    assert_text "Saved 1 purchase from 1 invoice", wait: 10
    assert_equal 4, paper.reload.level
    assert_equal Date.new(2028, 1, 15), paper.purchases.sole.expires_on
  end

  test "a printed receipt shows how many of its two QR codes are read, not boxes to tick" do
    sign_in
    visit scan_household_supplies_path(households(:home), mode: "receipt")
    assert_text "0 of 2 QR codes read"
    assert_text "Left QR · still needed"
    assert_selector "a[aria-current=page]", text: "Printed receipt"
  end
end
