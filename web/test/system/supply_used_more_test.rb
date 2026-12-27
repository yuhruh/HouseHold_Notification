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

  test "several brands: pick how many, then the brand; one with too few left takes the rest from the next" do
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
      # Pantene has 1: it stays on, saying where the other one comes from
      assert_selector "button[aria-label='Pantene 700ml: Used 1 here, Used 1 from Lux Shampoo 750ml']:not([disabled]) [data-spill]", text: "Used 1 here, Used 1 from Lux Shampoo 750ml"
      assert_selector "[data-used-amount-target=mark]", exact_text: "−1", count: 1
      assert_selector "[data-used-amount-target=mark]", exact_text: "−2", count: 1
      click_on "3"
      assert_selector "button[aria-label='Pantene 700ml: Used 1 here, Used 2 from Lux Shampoo 750ml']"
      assert_selector "button[aria-label='Lux Shampoo 750ml: Used 2 here, Used 1 from Pantene 700ml']"
      click_on "2"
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

  test "one brand in two batches: Used 2 on the old batch with 1 left takes 1 from each in one tap" do
    home = households(:home)
    soap = home.supplies.create!(name: "Dish soap refill", unit: "pack", level: 0, guess_days_per_unit: 30)
    Supplies::LogPurchase.call(soap, { quantity: 1, total_price: 70, purchased_on: home.today - 60, left_before: 0, product_name: "Dish soap 800g", expires_on: Date.new(2031, 5, 8) }, user: users(:alex))
    Supplies::LogPurchase.call(soap.reload, { quantity: 8, total_price: 542, purchased_on: home.today, left_before: 1, product_name: "Dish soap 800g", expires_on: Date.new(2031, 10, 21) }, user: users(:alex))
    row = "#row_supply_#{soap.id}"
    sign_in

    visit household_supplies_path(home, tab: "all")
    find("#{row} summary", text: "Used 1 pack").click
    within("#{row} details[open]") do
      click_on "2"
      old = find("button[data-used-amount-target=choice]:not([disabled])", text: "May 08, 2031")
      assert_selector "[data-spill]", text: "Used 1 here, Used 1 from Oct 21"
      assert_equal "−1", old.find("[data-used-amount-target=mark]").text
      shot "7-split"
      old.send_keys(:enter)
    end
    assert_selector "#{row} [data-controller=used-line]", text: "Used 2 Dish soap 800g · 9 → 7 packs left", wait: 5
    assert_selector "li#{row}[data-used-flash] span[data-used-was]", text: "9 →", visible: true
    assert_equal [ [ Date.new(2031, 10, 21), 7 ] ], soap.reload.brands.batches.map { [ it.expires_on, it.left ] }

    within("#{row} [data-controller=used-line]") { click_on "Undo" }
    assert_selector "#{row} [data-controller=used-line]", text: "Undone · 9 packs left", wait: 5
    assert_equal 9, soap.reload.level
  end

  test "item page: the old batch with 1 left keeps 2 and 3, says how they split, and 2 takes 1 from each" do
    home = households(:home)
    soap = home.supplies.create!(name: "Dish soap refill", unit: "pack", level: 0, guess_days_per_unit: 30)
    Supplies::LogPurchase.call(soap, { quantity: 1, total_price: 70, purchased_on: home.today - 60, left_before: 0, product_name: "Dish soap 800g", expires_on: Date.new(2031, 5, 8) }, user: users(:alex))
    Supplies::LogPurchase.call(soap.reload, { quantity: 8, total_price: 542, purchased_on: home.today, left_before: 1, product_name: "Dish soap 800g", expires_on: Date.new(2031, 10, 21) }, user: users(:alex))
    sign_in

    visit household_supply_path(home, soap)
    find("details[data-brand-use] summary", match: :first).click
    within("details[data-brand-use][open]") do
      assert_selector "[data-split-note]", text: "2 or 3: Used 1 here, 1 or 2 from Oct 21"
      assert_selector "button[aria-label='Used 3: Expires May 08, 2031 (Used 1 here, 2 from Oct 21)']:not([disabled])"
      shot "8-page-split"
      find("button[aria-label='Used 2: Expires May 08, 2031 (Used 1 here, 1 from Oct 21)']").send_keys(:enter)
    end
    assert_selector "[data-controller=used-line]", text: "Used 2 Dish soap 800g · 9 → 7 packs left", wait: 5
    assert_equal [ [ Date.new(2031, 10, 21), 7 ] ], soap.reload.brands.batches.map { [ it.expires_on, it.left ] }
  end

  test "item page: Inventory › Update shows a ✓ line under it, green card and 3 → 1, gone by itself" do
    soda = supply("Sprite 600ml", "bottle", 3)
    sign_in

    visit household_supply_path(households(:home), soda)
    fill_in "supply_count_level", with: "1"
    click_on "Update"
    section = "section#forecast_supply_#{soda.id}"
    assert_selector "#{section}[data-used-flash] form + [data-controller=used-line]", text: "Count saved · 3 → 1 bottle left", wait: 5
    assert_no_selector "[data-controller=supply-toast]"
    shot "9-count-line"
    assert_no_selector "#{section} [data-controller=used-line]", wait: 10
    assert_no_selector "#{section}[data-used-flash]"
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
