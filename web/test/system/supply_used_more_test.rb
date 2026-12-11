require "test_helper"

# "Used 1 roll ▾": the ▾ opens "How many rolls did you use?" (2, 3, 4, 6 save right away; Other takes any
# number), and with several brands "Which one did you use?" gets 1 · 2 · 3 · Other on top (used-amount)
class SupplyUsedMoreTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["USED_MORE_SHOTS"]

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

  test "phone: ▾ then 3 saves Used 3; Other refuses more than is left and saves any number up to it" do
    home = households(:home)
    paper = supply("Toilet paper", "roll", 12)
    sign_in

    visit household_supplies_path(home, tab: "all")
    shot "1-all"
    find("summary[aria-label='Used more than 1: Toilet paper']").click
    assert_selector "#row_supply_#{paper.id} details[open] p", text: "How many rolls did you use?"
    shot "2-open"
    find("#row_supply_#{paper.id} button[aria-label='Used 3 rolls: Toilet paper']").click
    assert_selector "#supply_toast", text: "Used 3 · 9 rolls left", wait: 5
    shot "3-saved"
    assert_equal 9, paper.reload.level

    find("summary[aria-label='Used more than 1: Toilet paper']").click
    within("#row_supply_#{paper.id} details[open]") do
      find("input[aria-label='How many rolls']").set("15")
      click_on "Save"
    end
    assert_selector "#supply_toast", text: "Only 9 rolls left.", wait: 5
    shot "4-too-many"
    assert_equal 9, paper.reload.level

    within("#row_supply_#{paper.id} details[open]") do
      find("input[aria-label='How many rolls']").set("5")
      click_on "Save"
    end
    assert_selector "#supply_toast", text: "Used 5 · 4 rolls left", wait: 5
    assert_equal 4, paper.reload.level

    visit household_supply_path(home, paper)
    find("summary[aria-label='Used more than 1: Toilet paper']").click
    assert_selector "#forecast_supply_#{paper.id} details[open] button[aria-label='Used 6 rolls: Toilet paper'][disabled]"
    shot "5-item-page"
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
      find("button[aria-label='Used 2: Lux Shampoo 750ml']").click
    end
    assert_selector "#supply_toast", text: "Used 2 Lux Shampoo 750ml · 1 bottle left", wait: 5
    assert_equal [ [ "Pantene 700ml", 1 ] ], shampoo.reload.brands.list.map { [ it.name, it.known ] }
  end

  test "several brands: after a pick the menu stays open, so a second brand is one more pick; Done closes it" do
    home = households(:home)
    shampoo = home.supplies.create!(name: "Shampoo", unit: "bottle", level: 0, guess_days_per_unit: 30)
    [ [ "Pantene", 3, 9 ], [ "Dove", 2, 6 ], [ "Lux", 1, 3 ] ].each do |name, quantity, ago|
      Supplies::LogPurchase.call(shampoo.reload, { quantity:, total_price: 300, purchased_on: home.today - ago, left_before: shampoo.level, product_name: name }, user: users(:alex))
    end
    sign_in

    visit household_supplies_path(home, tab: "all")
    find("#row_supply_#{shampoo.id} summary", text: "Used 1 bottle").click
    within("#row_supply_#{shampoo.id} details[open]") do
      click_on "2"
      find("button[aria-label='Used 2: Pantene']").click
    end
    assert_selector "#supply_toast", text: "Used 2 Pantene · 4 bottles left", wait: 5
    within("#row_supply_#{shampoo.id} details[open]") do
      assert_selector "p", text: "Used any other?"
      assert_selector "div", text: "✓ Used 2 · Pantene"
      assert_selector "button[aria-pressed=true]", text: "1"
      shot "7-stays-open"
      find("button[aria-label='Used one Dove']").click
    end
    assert_selector "#supply_toast", text: "Used 1 Dove · 3 bottles left", wait: 5
    within("#row_supply_#{shampoo.id} details[open]") do
      assert_selector "div.bg-emerald-50", count: 2
      shot "8-two-picks"
      find("button[data-action='dropdown#hide']").click
    end
    assert_no_selector "#row_supply_#{shampoo.id} details[open]"
    assert_equal [ 2, 1 ], shampoo.reload.counts.where(used_one: true).order(:id).map(&:used_count)
    assert_equal [ "Pantene", "Dove" ], shampoo.counts.where(used_one: true).order(:id).map(&:used_product)
  end
end
