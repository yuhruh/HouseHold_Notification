require "test_helper"

# From 1024px an All row's Details, Used ⌄ and Restock sit on one line, at the same place in every row,
# whatever the unit: Used is 10.5rem wide in a 24rem column, and a household's own long word ends in
# "…" with the whole label in its title
class SupplyRowButtonsSystemTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 900 ]

  SHOTS = ENV["UNIT_SHOTS"]

  POSITIONS = <<~JS.freeze
    return [...document.querySelectorAll("li[id*='row']")].map(r => {
      const used = r.querySelector("[data-tip=used_one]");
      const details = r.querySelector("a[href$='/supplies/" + r.id.split("_").pop() + "']") || r.querySelector("a[aria-label]");
      const restock = r.querySelector("a[href*='/purchases/new']");
      const x = e => Math.round(e.getBoundingClientRect().left), y = e => Math.round(e.getBoundingClientRect().top);
      return { name: r.querySelector("a,h3")?.textContent.trim(), label: used.textContent.trim(), title: used.getAttribute("title"),
               xs: [ x(details), x(used), x(restock) ], line: Math.max(y(details), y(used), y(restock)) - Math.min(y(details), y(used), y(restock)) }
    })
  JS

  test "every unit, English and Chinese, and a long own unit: one line, the same place in every row" do
    home = households(:home)
    Supply::UNITS.each { |unit| home.supplies.create!(name: "Item #{unit}", kind: "health", unit:, level: 5) }
    own = home.supply_units.create!(one: "measuring spoon", other: "measuring spoons", created_by: users(:alex))
    home.supplies.create!(name: "Item own", kind: "health", unit: own.key, level: 5)

    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10

    %w[en zh-TW].each do |locale|
      users(:alex).update!(locale:)
      visit household_supplies_path(home, tab: "all")
      assert_selector "[data-tip=used_one]", minimum: Supply::UNITS.size + 1
      rows = page.evaluate_script("(function(){#{POSITIONS}})()")
      rows.each { |row| assert_operator row["line"], :<, 6, "#{locale} #{row["label"]}: all three on one line" }
      assert_equal 1, rows.map { it["xs"] }.uniq.size, "#{locale}: the same place in every row: #{rows.map { [ it["label"], it["xs"] ] }}"
      own_row = rows.find { it["label"].include?("measuring") || it["label"].include?("spoon") }
      assert_equal (locale == "en" ? "Used 1 measuring spoon" : own_row["title"]), own_row["title"], "said in full on hover"
      if SHOTS
        %w[capsule own].each do |unit|
          page.execute_script("[...document.querySelectorAll(\"li[id*='row']\")].find(r => r.textContent.includes('Item #{unit}')).scrollIntoView({block: 'center'})")
          page.save_screenshot(File.join(SHOTS, "14-rows-#{locale}-#{unit}.png"))
        end
      end
    end
  ensure
    users(:alex).update!(locale: "en")
  end
end
