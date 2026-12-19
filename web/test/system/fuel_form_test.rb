require "test_helper"

# Log a fill-up: you type what you paid and the odometer; the form works out the litres from the price
# (中油's list, or last time's at that station) and the discount, then this tank's km/L and the price per
# litre against the last fill-up of the same fuel; it questions an odometer below the last one and a big
# gap (fuel_form_controller). Where: your stations as buttons, 📍 Change station for 中油's list and other
# brands (station_sheet_controller); a station picked there becomes the first button. Fuel starts on the
# vehicle's usual one and asks when another is tapped. + Log a fill-up asks Scan or Type once and remembers it
class FuelFormTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["FUEL_SHOTS"]

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  test "phone: Paid and the odometer, the litres and km/L worked out; Type it in is remembered" do
    home = households(:home)
    car = make_vehicle(home, tank_litres: 50)
    mock_car_fill_ups(car)
    FuelPrice.create!(fuel: "95", price: 30.5, effective_on: Date.new(2026, 12, 1))
    sign_in

    visit household_vehicles_path(home, locale: "en")
    shot "1-overview"
    find("[data-vehicle-card]", text: /Car|汽車/).find("a[data-log-fill-up]").click
    assert_selector "dialog[open]"
    shot "2-how"
    find("dialog[open] a[data-fill-up-way-way-param=type]").click

    assert_selector "form[data-controller=fuel-form]"
    find("#fill_up_paid").set("793")
    find("#fill_up_odometer").set("42950")
    assert_selector "[data-fuel-form-target=odometerNote]", text: /42,566.*\+384/
    # 中油's 95 at NT$30.5, no station yet so tagged check: 793 ÷ 30.5 = 26 L; 384 km on 26 L; 30.5 against 29.1 last time
    assert_selector "[data-fuel-form-target=priceOut]", text: "NT$30.5/L"
    assert_selector "[data-fuel-form-target=priceTag][data-kind=check]"
    assert_selector "[data-fuel-form-target=litresOut]", text: "26 L"
    assert_selector "[data-fuel-form-target=kml]", text: "14.8 km/L"
    assert_selector "[data-fuel-form-target=change]", text: /NT\$30\.5\/L.*▲ 1\.4/
    shot "3-typed"

    find("#fill_up_odometer").set("42000")
    assert_selector "[data-fuel-form-target=odometerWarn]", visible: true
    find("#fill_up_odometer").set("45000")
    assert_selector "[data-fuel-form-target=missedRow]:not(.hidden)"
    find("#fill_up_odometer").set("42950")
    find("#fill_up_paid").set("2000")
    assert_selector "[data-fuel-form-target=litresWarn]", visible: true
    find("#fill_up_paid").set("793")

    find("button[type=submit]", text: /Save fill-up|儲存加油紀錄/).click
    assert_selector "[data-fill-up-list]", wait: 5
    saved = car.fill_ups.order(:odometer).last
    assert_equal [ 793, 26.0, 30.5, "list" ], [ saved.paid, saved.litres.to_f, saved.unit_price.to_f, saved.price_source ]
    shot "4-saved"

    # Remembered: the car's button goes straight to the form now
    visit household_vehicles_path(home)
    find("[data-vehicle-card]", text: /Car|汽車/).find("a[data-log-fill-up]").click
    assert_selector "form[data-controller=fuel-form]"
    assert_no_selector "dialog[open]"
  end

  test "phone: Where buttons, Fuel asks, 📍 Change station, ✎ discount and ✎ litres" do
    home = households(:home)
    car = make_vehicle(home, tank_litres: 50)
    fills = mock_car_fill_ups(car)
    fills[0].update!(station: "台塑 南京站", brand: "formosa", unit_price: 30.9, discount_value: nil)
    fills[1].update!(station: "福懋 內湖站", brand: "fu_mao", discount_mode: "total", discount_value: 10, discount_kind: "Member")
    fills[4].update!(station: "中油 民生站", brand: "cpc", cpc_station_code: "D1", discount_mode: "per_litre", discount_value: 0.8, discount_kind: "Self-service", price_source: "list")
    FuelPrice.create!(fuel: "95", price: 32.7, effective_on: Date.new(2026, 12, 1))
    FuelPrice.create!(fuel: "98", price: 34.7, effective_on: Date.new(2026, 12, 1))
    CpcStation.create!(code: "D2041", name: "八堵站", city: "基隆市", district: "暖暖區", lat: 25.104, lng: 121.726, self_service: true)
    sign_in

    visit new_household_fill_up_path(home, vehicle_id: car.id, locale: "en")
    assert_selector "[data-where] button[aria-pressed=true]", text: "中油 民生站"
    find("#fill_up_paid").set("1000")
    find("#fill_up_odometer").set("42950")
    # 中油's price less last time's NT$0.8 there: 1000 ÷ 31.9
    assert_selector "[data-fuel-form-target=priceTag]", text: "中油 price"
    assert_selector "[data-fuel-form-target=discountOut]", text: "−NT$0.8/L"
    assert_selector "[data-fuel-form-target=discountTag]", text: "last time here"
    assert_selector "[data-fuel-form-target=litresOut]", text: "31.35 L"
    # Both prices: 中油's posted one struck through, what a litre cost after the discount in bold
    assert_selector "s[data-fuel-form-target=postedOut]", text: "NT$32.7"
    assert_selector "[data-fuel-form-target=priceOut]", text: "NT$31.9/L"
    assert_selector "[data-fuel-form-target=priceNote]", text: "NT$32.7 − your NT$0.8 off"
    shot "5-paid-and-odometer"

    # ✎ Discount 1.2: the posted price stays, the price after it and the litres move
    find("[data-fuel-form-target=discountRow] summary").click
    find("#fill_up_discount_value").set("1.2")
    assert_selector "s[data-fuel-form-target=postedOut]", text: "NT$32.7"
    assert_selector "[data-fuel-form-target=priceOut]", text: "NT$31.5/L"
    assert_selector "[data-fuel-form-target=litresOut]", text: "31.75 L"
    assert_selector "[data-fuel-form-target=discountTag]", text: "you"
    shot "8-discount-changed"

    # 台塑: the price typed there last time; the 1.2 you typed was for 民生, so no discount here
    find("[data-where] button", text: "台塑 南京站").click
    assert_selector "[data-fuel-form-target=priceOut]", text: "NT$30.9/L"
    assert_selector "s[data-fuel-form-target=postedOut]", visible: :hidden
    assert_selector "[data-fuel-form-target=discountOut]", text: "No discount"
    assert_selector "[data-fuel-form-target=litresOut]", text: "32.36 L"
    # 98 there: no price of its own, so 中油's, to check; not the car's usual 95, so it asks under Fuel
    assert_selector "[data-fuel-form-target=fuelTag]", text: "usual: 95"
    assert_no_selector "[data-fuel-form-target=fuelWarn]"
    find("label", text: "98").click
    assert_selector "[data-fuel-form-target=priceOut]", text: "NT$34.7/L"
    assert_selector "[data-fuel-form-target=priceTag]", text: "check"
    assert_selector "[data-fuel-form-target=fuelWarn]", text: "Car usually takes 95. 98 this time?"
    assert_selector "label[data-off-usual]", text: "98"
    shot "10-fuel-asks"
    find("button", text: "Back to 95").click
    assert_no_selector "[data-fuel-form-target=fuelWarn]"
    assert_selector "input[name='fill_up[fuel]'][value='95']:checked", visible: :all
    assert_selector "[data-fuel-form-target=priceOut]", text: "NT$30.9/L"

    # + Other station…: 中油's list, a self-service station never used: its discount, to check
    find("button[data-change-station]", text: "Change station").click
    assert_selector "dialog[open]"
    find("dialog[open] input[type=search]").set("八堵")
    find("dialog[open] button", text: /中油 八堵站.*自助/m).click
    assert_no_selector "dialog[open]"
    # It joins Where as the first button, pressed; 台塑 isn't any more
    assert_selector "[data-where] button:first-child[aria-pressed=true]", text: "中油 八堵站"
    assert_selector "[data-where] button[aria-pressed=false]", text: "台塑 南京站"
    assert_selector "[data-where] button[data-station]", count: 4
    shot "11-picked-joins-where"
    assert_selector "[data-fuel-form-target=discountOut]", text: "−NT$0.8/L"
    assert_selector "[data-fuel-form-target=discountTag]", text: "check"
    assert_selector "[data-fuel-form-target=litresOut]", text: "31.35 L"

    # A brand alone is enough: "Use 台亞" with no name saves the brand as the station
    find("button[data-change-station]", text: "Change station").click
    find("dialog[open] button", text: "Taiya").click
    find("dialog[open] button", text: "Use 台亞").click
    assert_no_selector "dialog[open]"
    assert_selector "[data-where] button:first-child[aria-pressed=true]", text: "台亞"
    assert_selector "[data-where] button[data-station]", count: 4 # the least used, last, went
    assert_equal "taiya", find("#fill_up_brand", visible: :all).value
    # 台亞 posts no price: 中油's, said so
    assert_selector "[data-fuel-form-target=priceTag]", text: "check"
    assert_selector "[data-fuel-form-target=priceNote]", text: "台亞 posts no price", visible: :all

    # Other has no name to fall back on: the button waits, with a red line, until one is typed
    find("button[data-change-station]", text: "Change station").click
    find("dialog[open] button[data-station-sheet-brand-param=other]").click
    assert_selector "dialog[open] button[disabled]", text: "Use this"
    assert_selector "dialog[open] [data-station-sheet-target=nameError]", text: "Type the station's name"
    shot "9-other-needs-name"
    find("dialog[open] input[placeholder*='Station name']").set("Riverside")
    assert_no_selector "dialog[open] [data-station-sheet-target=nameError]"
    assert_selector "dialog[open] button:not([disabled])", text: "Use this"

    # Another brand: 福懋, then the station's name; it's one used before, so its discount and price come in
    find("dialog[open] button", text: "Fu Mao").click
    shot "7-other-brand"
    find("dialog[open] input[placeholder*='Station name']").set("內湖站")
    find("dialog[open] button", text: "Use 福懋").click
    assert_selector "[data-where] button[aria-pressed=true]", text: "福懋 內湖站"
    assert_selector "[data-fuel-form-target=discountOut]", text: "−NT$10"
    assert_selector "[data-fuel-form-target=litresOut]", text: "33.11 L" # (1000 + 10) ÷ 30.5

    # ✎ Discount → No discount (still open from the 1.2); ✎ Litres off the pump → the price is worked out
    discount_row = find("[data-fuel-form-target=discountRow]")
    discount_row.find("summary").click unless discount_row[:open]
    find("[data-fuel-form-target=discountRow] button", text: "No discount").click
    assert_selector "[data-fuel-form-target=discountTag]", text: "you"
    assert_selector "[data-fuel-form-target=litresOut]", text: "32.79 L"
    find("[data-fuel-form-target=litresRow] summary").click
    find("#fill_up_litres").set("32")
    assert_selector "[data-fuel-form-target=priceOut]", text: "NT$31.25/L"
    assert_selector "[data-fuel-form-target=priceTag]", text: "worked out"
    shot "6-changed"

    # 98 this time, and from now on: the car's usual fuel becomes 98
    find("label", text: "98").click
    find("[data-fuel-form-target=makeUsual]").check
    find("button[type=submit]", text: "Save fill-up").click
    assert_selector "[data-fill-up-list]", wait: 5
    saved = car.fill_ups.order(:odometer).last
    assert_equal [ 1000, 32.0, 31.25, "福懋 內湖站", "fu_mao", nil, "typed" ],
                 [ saved.paid, saved.litres.to_f, saved.unit_price.to_f, saved.station, saved.brand, saved.discount_value, saved.price_source ]
    assert_equal [ "98", "98" ], [ saved.fuel, car.reload.fuel ]
  end
end
