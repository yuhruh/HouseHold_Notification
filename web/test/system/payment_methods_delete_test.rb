require "test_helper"

# Settings › Payment Methods on a computer: Delete on a used method opens why with Archive instead (Keep it
# closes it); on a never-used one the browser asks, then it's gone
class PaymentMethodsDeleteSystemTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 900 ]

  SHOTS = ENV["PAYMENT_SHOTS"]

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  setup do
    page.current_window.resize_to(1280, 900)
    @home = households(:home)
    Categories::Seed.call(@home)
    water = @home.categories.find_by!(name_zh: "水費")
    @test_card = @home.payment_methods.create!(name: "test", kind: "card", last4: "3344", user: users(:alex))
    @bank = @home.payment_methods.create!(name: "CTBC transfer", kind: "bank", user: users(:alex))
    3.times { @home.records.create!(record_type: "expense", category: water, period: Period.parse(2026, "1月"), payment_method: @bank) }
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  test "Delete: why for a used method, ask then delete for a never-used one" do
    visit household_payment_methods_path(@home, locale: "en")
    bank = find("li[data-payment-method='#{@bank.id}']")
    assert_selector "[data-payment-method-why]", visible: :hidden
    bank.find("summary").click
    shot "0-menu"
    bank.find("button[data-payment-method-delete]").click
    assert_selector "[data-payment-method-why]", visible: true, text: "CTBC transfer can't be deleted: it's on 3 bills."
    assert_equal "Archive CTBC transfer", page.evaluate_script("document.activeElement.textContent").strip
    shot "1-why"
    assert_equal false, page.evaluate_script("document.querySelector('li[data-payment-method=\"#{@bank.id}\"] details').open"),
                 "the ⋯ menu closes when the why line opens"
    bank.click_on "Keep it"
    assert_selector "[data-payment-method-why]", visible: :hidden
    assert_equal "More for CTBC transfer", page.evaluate_script("document.activeElement.getAttribute('aria-label')"), "back to ⋯"

    find("li[data-payment-method='#{@test_card.id}'] summary").click
    accept_confirm("Delete test ··3344? It was never used, so nothing else changes. This can't be undone.") do
      find("li[data-payment-method='#{@test_card.id}'] button[data-payment-method-delete]").click
    end
    assert_text "test ··3344 was deleted."
    assert_no_selector "li[data-payment-method='#{@test_card.id}']"
    shot "2-deleted"

    bank = find("li[data-payment-method='#{@bank.id}']")
    bank.find("summary").click
    bank.find("button[data-payment-method-delete]").click
    bank.click_on "Archive CTBC transfer"
    assert_selector "li[data-payment-method='#{@bank.id}']", text: "archived"
    assert @bank.reload.archived_at
  end
end
