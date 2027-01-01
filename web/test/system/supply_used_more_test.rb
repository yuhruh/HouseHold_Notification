require "test_helper"

# "Used 1 roll" opens one menu on every item (used-pick): how many, typed or with − and +, and one Save that
# says what it records; with several brands "Which one did you use?" first. More than is left turns Save
# off; more than the item usually takes warns, with "Use 1 instead" and "Save: used 6 rolls anyway"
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

  test "phone: Used 1 opens how many; + or typing, Save records it; more than is left turns Save off" do
    home = households(:home)
    paper = supply("Toilet paper", "roll", 12)
    row = "#row_supply_#{paper.id}"
    sign_in

    visit household_supplies_path(home, tab: "all")
    shot "1-all"
    find("summary[aria-label='Used 1 roll: Toilet paper']").click
    within("#{row} details[open]") do
      assert_selector "label", text: "How many rolls did you use?"
      assert_selector "button[type=submit]", text: "Save: used 1 roll"
      assert_selector "p", text: "12 → 11 left"
      shot "2-open"
      2.times { find("button[aria-label='One more']").click }
      assert_selector "button[type=submit]:not([disabled])", text: "Save: used 3 rolls"
    end
    assert_equal 12, paper.reload.level, "the number only picks"
    within("#{row} details[open]") { find("button[type=submit]", text: "Save: used 3 rolls").send_keys(:enter) }
    assert_selector "#{row} [role=status]", text: "Used 3 · 12 → 9 rolls left", wait: 5
    shot "3-saved"
    assert_equal 9, paper.reload.level

    find("summary[aria-label='Used 1 roll: Toilet paper']").click
    within("#{row} details[open]") do
      find("input[name=amount]").set("15")
      assert_selector "[role=alert]", text: "Only 9 left in all. Type 9 or fewer."
      assert_selector "button[type=submit][disabled]", exact_text: "Save"
      shot "4-too-many"
      find("input[name=amount]").set("５")
      find("button[type=submit]", text: "Save: used 5 rolls").send_keys(:enter)
    end
    assert_selector "#{row} [role=status]", text: "Used 5 · 9 → 4 rolls left", wait: 5
    assert_equal 4, paper.reload.level
  end

  test "phone: more than usual warns; Use 1 instead puts 1 back, and Save anyway saves what was typed" do
    home = households(:home)
    paper = supply("Toilet paper", "roll", 20)
    3.times { Supplies::RecordCount.used_one(paper.reload, user: users(:alex)) }
    card = "#card_supply_#{paper.id}"
    paper.favorites.create!(user: users(:alex))
    sign_in

    visit household_supplies_path(home, tab: "favorites")
    find("summary[aria-label='Used 1 roll: Toilet paper']").click
    within("#{card} details[open]") do
      find("input[name=amount]").set("2")
      assert_no_selector "[data-used-pick-target=warn]", visible: true
      find("input[name=amount]").set("6")
      assert_selector "[data-used-pick-target=warn]", text: "More than usual. You usually use 1 roll at a time (most at once: 1). A typo?"
      assert_selector "button[type=submit][data-anyway]", text: "Save: used 6 rolls anyway"
      shot "9-more-than-usual"
      click_on "Use 1 instead"
      assert_equal "1", find("input[name=amount]").value
      assert_no_selector "[data-used-pick-target=warn]", visible: true
      assert_selector "button[type=submit]:not([data-anyway])", text: "Save: used 1 roll"
      find("input[name=amount]").set("6")
      find("button[type=submit]", text: "Save: used 6 rolls anyway").send_keys(:enter)
    end
    assert_selector "#{card} [role=status]", text: "Used 6 · 17 → 11 rolls left", wait: 5
    shot "10-line"
    assert_equal 11, paper.reload.level
  end

  test "several brands: the first line is picked; typing more than it has splits, too many is refused, and Save closes the menu" do
    home = households(:home)
    shampoo = home.supplies.create!(name: "Shampoo", unit: "bottle", level: 0, guess_days_per_unit: 30)
    Supplies::LogPurchase.call(shampoo, { quantity: 1, total_price: 145, purchased_on: home.today - 30, left_before: 0, product_name: "Pantene 700ml" }, user: users(:alex))
    Supplies::LogPurchase.call(shampoo.reload, { quantity: 2, total_price: 398, purchased_on: home.today, left_before: 1, product_name: "Lux Shampoo 750ml" }, user: users(:alex))
    row = "#row_supply_#{shampoo.id}"
    sign_in

    visit household_supplies_path(home, tab: "all")
    # ✕ closes it, saving nothing
    find("#{row} summary", text: "Used 1 bottle").click
    within("#{row} details[open]") { find("button[aria-label=Cancel]").click }
    assert_no_selector "#{row} details[open]"

    find("#{row} summary", text: "Used 1 bottle").click
    within("#{row} details[open]") do
      assert_selector "input[name=line][value='product:Pantene 700ml']:checked", visible: :all
      assert_equal "1", find("input[name=amount]").value
      assert_selector "button[type=submit]", text: "Save: used 1 bottle"
      assert_selector "p", text: "3 → 2 left"
      find("button[aria-label='One more']").click
      # Pantene has 1: the other one comes from Lux, said before saving
      assert_selector "[data-used-pick-target=note]", text: "Only 1 in that one: 1 from Pantene 700ml + 1 from Lux Shampoo 750ml"
      assert_selector "button[type=submit]", text: "Save: used 2 bottles"
      shot "6-brands"
      click_on "Use 1 instead"
      assert_equal "1", find("input[name=amount]").value
      assert_no_selector "[data-used-pick-target=note]"

      find("input[name=amount]").set("4")
      assert_selector "[role=alert]", text: "Only 3 left in all. Type 3 or fewer."
      assert_selector "button[type=submit][disabled]"
      find("input[name=amount]").set("x")
      assert_selector "[role=alert]", text: "Type a whole number, 1 or more."
      find("input[name=amount]").set("２")
      assert_no_selector "[role=alert]"
      find("label", text: "Lux Shampoo 750ml").click
      assert_no_selector "[data-used-pick-target=note]"
      # Pressed with the keyboard: on CI's Linux Chrome another element can sit over the button's centre at phone width
      find("button[type=submit]:not([disabled])", text: "Save: used 2 bottles").send_keys(:enter)
    end
    assert_selector "#{row} [data-controller=used-line]", text: "Used 2 Lux Shampoo 750ml · 3 → 1 bottle left", wait: 5
    assert_selector "li#{row}[data-used-flash] span[data-used-was]", text: "3 →", visible: true
    assert_no_selector "#{row} details[open]"
    assert_no_selector "[data-controller=supply-toast]"
    assert_equal [ [ "Pantene 700ml", 1 ] ], shampoo.reload.brands.list.map { [ it.name, it.known ] }
  end

  test "one brand in two batches: 2 on the old batch with 1 left takes 1 from each, says so, and one Undo takes both back" do
    home = households(:home)
    soap = home.supplies.create!(name: "Dish soap refill", unit: "pack", level: 0, guess_days_per_unit: 30)
    Supplies::LogPurchase.call(soap, { quantity: 1, total_price: 70, purchased_on: home.today - 60, left_before: 0, product_name: "Dish soap 800g", expires_on: Date.new(2031, 5, 8) }, user: users(:alex))
    Supplies::LogPurchase.call(soap.reload, { quantity: 8, total_price: 542, purchased_on: home.today, left_before: 1, product_name: "Dish soap 800g", expires_on: Date.new(2031, 10, 21) }, user: users(:alex))
    row = "#row_supply_#{soap.id}"
    sign_in

    visit household_supplies_path(home, tab: "all")
    find("#{row} summary", text: "Used 1 pack").click
    within("#{row} details[open]") do
      find("input[name=amount]").set("2")
      assert_selector "[data-used-pick-target=note]", text: "Only 1 in that one: 1 from May 08 + 1 from Oct 21"
      shot "7-split"
      find("button[type=submit]", text: "Save: used 2 packs").send_keys(:enter)
    end
    assert_selector "#{row} [data-controller=used-line]", text: "Used 2 · 1 from May 08, 1 from Oct 21 · 9 → 7 packs left", wait: 5
    assert_selector "li#{row}[data-used-flash] span[data-used-was]", text: "9 →", visible: true
    assert_equal [ [ Date.new(2031, 10, 21), 7 ] ], soap.reload.brands.batches.map { [ it.expires_on, it.left ] }

    within("#{row} [data-controller=used-line]") { click_on "Undo" }
    assert_selector "#{row} [data-controller=used-line]", text: "Undone · 9 packs left", wait: 5
    assert_equal 9, soap.reload.level
    assert_equal [ 1, 8 ], soap.brands.batches.map(&:left)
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
    assert_selector "[data-controller=used-line]", text: "Used 2 · 1 from May 08, 1 from Oct 21 · 9 → 7 packs left", wait: 5
    assert_equal [ [ Date.new(2031, 10, 21), 7 ] ], soap.reload.brands.batches.map { [ it.expires_on, it.left ] }
    # its Undo takes back both, not only the last
    within("[data-controller=used-line]") { click_on "Undo" }
    assert_selector "[data-controller=used-line]", text: "Undone · 9 packs left", wait: 5
    assert_equal [ 1, 8 ], soap.reload.brands.batches.map(&:left)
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
end
