require "test_helper"

# "Used 1 roll" asks first; "Used 1 roll ▾": the ▾ opens "How many rolls did you use?" (2, 3, 4, 6 and Other,
# any number, pick; Save records it), and with several brands "Which one did you use?" gets 1 · 2 · 3 · Other on top (used-amount)
class SupplyUsedMoreTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["USED_MORE_SHOTS"]

  # Phone width, whatever an earlier test sharing this 390×844 browser left it at (a computer-width window
  # opens these menus differently: in the middle, with a ✕)
  setup { page.current_window.resize_to(390, 844) }

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  # An item with its starting count, as New item saves it
  def supply(name, unit, level)
    households(:home).supplies.create!(name:, unit:, level:, level_at: Time.current, guess_days_per_unit: 4).tap do
      Supplies::RecordCount.call(it, level, user: users(:alex))
    end
  end

  test "phone: ▾ then 3 picks it and Save records Used 3; Other is off past what's left and saves any number up to it" do
    home = households(:home)
    paper = supply("Toilet paper", "roll", 12)
    row = "#row_supply_#{paper.id}"
    sign_in

    visit household_supplies_path(home, tab: "all")
    shot "1-all"
    find("summary[aria-label='Used more than 1: Toilet paper']").click
    assert_selector "#{row} details[open] p", text: "How many rolls did you use?"
    within("#{row} details[open]") do
      assert_selector "button[type=submit][disabled]", text: "Save"
      shot "2-open"
      find("label", exact_text: "3").click
      assert_selector "button[type=submit]:not([disabled])", text: "Save: used 3 rolls"
    end
    assert_equal 12, paper.reload.level, "a number only picks"
    within("#{row} details[open]") { click_on "Save: used 3 rolls" }
    assert_selector "#{row} [role=status]", text: "Used 3 · 12 → 9 rolls left", wait: 5
    shot "3-saved"
    assert_equal 9, paper.reload.level

    find("summary[aria-label='Used more than 1: Toilet paper']").click
    within("#{row} details[open]") do
      find("input[aria-label='How many rolls']").set("15")
      assert_selector "button[type=submit][disabled]", text: "Save"
      assert_selector "p.text-red-700", text: "9 rolls left"
      shot "4-too-many"
      find("input[aria-label='How many rolls']").set("５")
      click_on "Save: used 5 rolls"
    end
    assert_selector "#{row} [role=status]", text: "Used 5 · 9 → 4 rolls left", wait: 5
    assert_equal 4, paper.reload.level

    visit household_supply_path(home, paper)
    find("summary[aria-label='Used more than 1: Toilet paper']").click
    assert_selector "#forecast_supply_#{paper.id} details[open] input[type=radio][aria-label='6 rolls'][disabled]", visible: :all
    shot "5-item-page"
  end

  test "phone: Used 1 asks in place of the buttons; Yes saves, and the ✓ line with Undo shows on the card" do
    home = households(:home)
    paper = supply("Toilet paper", "roll", 3)
    card = "#card_supply_#{paper.id}"
    paper.favorites.create!(user: users(:alex))
    sign_in

    visit household_supplies_path(home, tab: "favorites")
    find("button[aria-label='Used 1 roll: Toilet paper']").click
    within(card) do
      assert_selector "[data-used-ask-question]", text: "Used 1 roll? 3 → 2 left"
      assert_no_text "Details"
      assert_no_selector "a", text: "Restock"
      shot "9-asks"
      click_on "✓ Save"
      assert_selector "[role=status]", text: "Used 1 · 3 → 2 rolls left", wait: 5
      assert_selector "a", text: "Details"
      shot "10-line"
    end
    assert_equal 2, paper.reload.level
  end

  test "several brands: pick how many, then the brand; one with too few left is off" do
    home = households(:home)
    shampoo = home.supplies.create!(name: "Shampoo", unit: "bottle", level: 0, guess_days_per_unit: 30)
    Supplies::LogPurchase.call(shampoo, { quantity: 1, total_price: 145, purchased_on: home.today - 30, left_before: 0, product_name: "Pantene 700ml" }, user: users(:alex))
    Supplies::LogPurchase.call(shampoo.reload, { quantity: 2, total_price: 398, purchased_on: home.today, left_before: 1, product_name: "Lux Shampoo 750ml" }, user: users(:alex))
    sign_in

    visit household_supplies_path(home, tab: "all")
    find("#row_supply_#{shampoo.id} summary", text: "Used 1 bottle").click
    within("#row_supply_#{shampoo.id} details[open]") do
      assert_selector "button[aria-pressed=true]", text: "1"
      click_on "2"
      assert_selector "button[aria-label='Used 2: Pantene 700ml'][disabled]"
      assert_selector "[data-used-amount-target=mark]", text: "−2", count: 2
      shot "6-brands"
      click_on "Other"
      find("input[aria-label='How many bottles']").set("x")
      assert_selector "button[data-used-amount-target=choice][disabled]", count: 2
      find("input[aria-label='How many bottles']").set("２")
      # Pressed with the keyboard once it's enabled: on CI's Linux Chrome another element can sit over
      # the button's centre at phone width, so a mouse click there may land on it instead
      find("button[aria-label='Used 2: Lux Shampoo 750ml']:not([disabled])").send_keys(:enter)
    end
    # Lux is used up and Pantene is the only brand left: no menu to come back to, so the ✓ line shows at once
    assert_selector "#row_supply_#{shampoo.id} [data-controller=used-line]", text: "Used 2 Lux Shampoo 750ml · 3 → 1 bottle left", wait: 5
    assert_selector "li#row_supply_#{shampoo.id}[data-used-flash] span[data-used-was]", text: "3 →", visible: true
    assert_no_selector "#row_supply_#{shampoo.id} details[open]"
    assert_no_selector "[data-controller=supply-toast]"
    assert_equal [ [ "Pantene 700ml", 1 ] ], shampoo.reload.brands.list.map { [ it.name, it.known ] }
  end

  test "several brands: each pick turns its brand green and keeps its −1; Done shows one ✓ line for all, and its Undo takes all back" do
    home = households(:home)
    shampoo = home.supplies.create!(name: "Shampoo", unit: "bottle", level: 0, guess_days_per_unit: 30)
    [ [ "Pantene", 3, 9 ], [ "Dove", 2, 6 ], [ "Lux", 1, 3 ] ].each do |name, quantity, ago|
      Supplies::LogPurchase.call(shampoo.reload, { quantity:, total_price: 300, purchased_on: home.today - ago, left_before: shampoo.level, product_name: name }, user: users(:alex))
    end
    row = "#row_supply_#{shampoo.id}"
    sign_in

    visit household_supplies_path(home, tab: "all")
    find("#{row} summary", text: "Used 1 bottle").click
    within("#{row} details[open]") do
      click_on "2"
      find("button[aria-label='Used 2: Pantene']").click
    end
    within("#{row} details[open]") do
      assert_selector "button.bg-emerald-50", text: "✓ Used 2 just now", wait: 5
      assert_no_selector "p", text: "Used any other?"
      assert_selector "button[aria-pressed=true]", text: "1"
      shot "7-stays-open"
      # The same one again: its −1 is still there
      find("button[aria-label='Used one Pantene']").click
    end
    within("#{row} details[open]") do
      assert_selector "div.bg-emerald-50", text: /Pantene.*None left.*✓ Used 3 just now/m, wait: 5
      assert_no_selector "button[aria-label='Used one Pantene']"
      find("button[aria-label='Used one Dove']").click
    end
    within("#{row} details[open]") do
      assert_selector "button.bg-emerald-50", text: "✓ Used 1 just now", wait: 5
      assert_selector "button", text: "Undo", count: 1
      assert_selector "button[aria-label='Undo: used 1 Dove']"
      shot "8-two-picks"
    end
    assert_no_selector "[data-controller=supply-toast]"
    assert_no_selector "li#{row}[data-used-flash]" # not green while the menu is open
    assert_no_selector "#{row} span[data-used-was]", visible: true
    find("#{row} button[data-action='dropdown#hide']", text: "Done").click

    assert_no_selector "#{row} details[open]"
    assert_selector "li#{row}[data-used-flash] span[data-used-was]", text: "6 →", visible: true
    within(row) do
      assert_selector "[data-controller=used-line]", text: "Used 4 bottles of 2 kinds · 6 → 2 bottles left"
      shot "9-line-for-all"
      click_on "Undo"
      assert_selector "[data-controller=used-line]", text: "Undone · 6 bottles left", wait: 5
    end
    assert_equal 0, shampoo.reload.counts.where(used_one: true).count

    # Closed by a tap outside: the same line
    find("#{row} summary", text: "Used 1 bottle").click
    within("#{row} details[open]") { find("button[aria-label='Used one Lux']").click }
    within("#{row} details[open]") { assert_selector "div.bg-emerald-50", text: "✓ Used 1 just now", wait: 5 }
    find("h1").click
    assert_selector "#{row} [data-controller=used-line]", text: "Used 1 Lux · 6 → 5 bottles left"
  end
end
