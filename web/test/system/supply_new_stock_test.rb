require "test_helper"

# New item's stock (new_stock_controller): Just bought says what there will be, "Used some already?"
# asks what's left; Already had some asks only for the count
class SupplyNewStockTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 900 ]

  setup do
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
    @home = households(:home)
  end

  test "just bought: all of it, unless Used some already? says how many are left" do
    visit new_household_supply_path(@home)
    fill_in "supply[name]", with: "Cat treats"
    fill_in "purchase[quantity]", with: "6"
    assert_text "You'll have 6: all you bought"
    fill_in "purchase[total_price]", with: "187"
    find("form button[type=submit]").click
    assert_text "Cat treats", wait: 5
    treats = @home.supplies.find_by!(name: "Cat treats")
    assert_equal 6, treats.reload.level
    assert_empty treats.counts

    visit new_household_supply_path(@home)
    fill_in "supply[name]", with: "Paper"
    fill_in "purchase[quantity]", with: "12"
    fill_in "purchase[total_price]", with: "289"
    click_on "Used some already?"
    fill_in "supply[level]", with: "5"
    find("form button[type=submit]").click
    assert_text "Paper", wait: 5
    assert_equal 5, @home.supplies.find_by!(name: "Paper").level
  end

  test "already had some: only the count" do
    visit new_household_supply_path(@home)
    fill_in "supply[name]", with: "Rice"
    find("label", text: "Already had some").click
    assert_no_field "purchase[quantity]"
    fill_in "supply_level_had", with: "3"
    find("form button[type=submit]").click
    assert_text "Rice", wait: 5
    rice = @home.supplies.find_by!(name: "Rice")
    assert_equal [ 3, 0 ], [ rice.level, rice.purchases.count ]
  end

  # The made-date box starts hidden, and this form switches off fields under something hidden: opening
  # it must switch Made on, Lasts and the unit back on (once, they stayed off: no calendar, no clicks).
  # Typed with real keys, not a script, so a switched-off field fails here
  def work_out_expires(side)
    side.find("[data-expiry-calc-target=opener]").click
    box = side.find("[data-expiry-calc-box]")
    made = box.find("input[type=date]")
    assert_no_selector "[data-expiry-calc-box] input:disabled, [data-expiry-calc-box] select:disabled", visible: true
    assert_equal made[:id], evaluate_script("document.activeElement.id")
    # Real keys, in whichever order this Chrome shows the parts (it follows the computer's region:
    # yyyy/mm/dd here and in the recording, mm/dd/yyyy in en-US). A wrong order is emptied, blurred and retried
    parts = { "y" => "2025", "m" => "01", "d" => "13" }
    left = -(made.rect.width / 2) + 8 # a click at the left edge lands on the first part
    %w[ymd mdy dmy].each do |order|
      made.click(x: left, y: 0)
      made.send_keys(*order.chars.map { parts.fetch(it) })
      break if made.value == "2025-01-13"
      execute_script("arguments[0].value = ''; arguments[0].blur()", made)
    end
    assert_equal "2025-01-13", made.value
    box.find("input[type=number]").send_keys("3")
    box.find("select").select "years"
    assert_equal "2028-01-13", side.find("input[name$='[expires_on]']").value
  end

  test "just bought: Made on + Lasts work Expires out, on a computer and a phone" do
    [ [ 1400, 900 ], [ 390, 844 ] ].each do |w, h|
      page.current_window.resize_to(w, h)
      visit new_household_supply_path(@home)
      fill_in "supply[name]", with: "Shampoo #{w}"
      fill_in "purchase[quantity]", with: "2"
      fill_in "purchase[total_price]", with: "300"
      bought = find("[data-new-stock-target=bought]")
      bought.find("summary").click
      work_out_expires(bought)
      find("form button[type=submit]").click
      assert_text "Shampoo #{w}", wait: 5
      assert_equal Date.new(2028, 1, 13), @home.supplies.find_by!(name: "Shampoo #{w}").purchases.last.expires_on
    end
  ensure
    page.current_window.resize_to(1400, 900)
  end

  test "already had some: Made on + Lasts work Expires out" do
    visit new_household_supply_path(@home)
    fill_in "supply[name]", with: "Soap"
    find("label", text: "Already had some").click
    fill_in "supply_level_had", with: "3"
    had = find("[data-new-stock-target=had]")
    had.find("summary").click
    work_out_expires(had)
    find("form button[type=submit]").click
    assert_text "Soap", wait: 5
  end
end
