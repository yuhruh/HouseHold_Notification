require "test_helper"

class FillUpsTest < ActionDispatch::IntegrationTest
  # A gas station e-invoice: AB12345678 · 2026-12-12 · total 0x2F6 (758) · seller 12345678
  HEAD = "AB12345678" "1151212" "1234" "000002F6" "000002F6" "00000000" "12345678" + ("x" * 24)

  setup do
    @home = households(:home)
    travel_to Time.zone.local(2026, 12, 12, 12)
    sign_in_as users(:alex)
    @car = make_vehicle(@home)
    mock_car_fill_ups(@car)
  end

  test "type a fill-up: just what you paid and the odometer; fuel is the car's usual one, price from 中油's list" do
    FuelPrice.create!(fuel: "95", price: 32.7, effective_on: Date.new(2026, 12, 8))
    FuelPrice.create!(fuel: "95", price: 33.1, effective_on: Date.new(2026, 12, 15)) # next week's, not yet
    @car.fill_ups.order(:odometer).last.update!(fuel: "98")
    get new_household_fill_up_path(@home, vehicle_id: @car.id)
    assert_response :success
    assert_select "form[data-controller=fuel-form]"
    assert_select "input[name='fill_up[filled_on]'][value='2026-12-12']"
    # The two you type come first, Paid with focus; Fuel is the car's usual one (95), not last time's 98;
    # another one asks (the question is filled in by the browser)
    assert_equal %w[fill_up[paid] fill_up[odometer]], css_select("[data-two-numbers] input[type=number]").map { it["name"] }
    assert_select "input[name='fill_up[paid]'][autofocus]"
    assert_select "input[name='fill_up[fuel]'][value='95'][checked]"
    assert_select "[data-fuel-form-target=fuelWarn][hidden] input[type=checkbox][name=make_usual_fuel]"
    assert_select "input[type=checkbox][name='fill_up[full_tank]']", count: 0
    assert_select "select[name='fill_up[filled_by_id]']", count: 0
    assert_select "input[name='fill_up[typed_total]']", count: 0
    form = css_select("form[data-controller=fuel-form]").first
    assert_equal({ "95" => 32.7 }, JSON.parse(form["data-fuel-form-list-value"]))
    assert_equal "litres", form["data-fuel-form-solve-value"]
    vehicles = JSON.parse(form["data-fuel-form-vehicles-value"])
    assert_equal({ "last" => 42_566, "full" => 42_566, "since" => 0.0, "since_paid" => 0.0, "tank" => nil, "fuel" => "95", "name" => @car.display_name }, vehicles[@car.id.to_s])

    # Saved with only Paid and the odometer (and the price the form had): the litres are worked out, without JavaScript too
    post household_fill_ups_path(@home), params: { fill_up: { vehicle_id: @car.id, filled_on: "2026-12-12", odometer: 42_900, fuel: "95", paid: "1000", paid_edited: "1",
                                                              unit_price: "32.7", price_source: "list", litres: "", discount_mode: "per_litre", discount_value: "0.8",
                                                              discount_kind: "credit card", full_tank: "true" } }
    assert_redirected_to household_vehicles_path(@home, view: "fill_ups")
    fill_up = @car.fill_ups.order(:odometer).last
    assert_equal [ 31.35, 1000, "list", "Credit card", users(:alex), users(:alex) ],
                 [ fill_up.litres.to_f, fill_up.paid, fill_up.price_source, fill_up.discount_kind, fill_up.filled_by, fill_up.created_by ]
  end

  test "the receipt's own total wins when typed" do
    post household_fill_ups_path(@home), params: { fill_up: { vehicle_id: @car.id, filled_on: "2026-12-12", odometer: 42_900, fuel: "95", litres: "24.0",
                                                              unit_price: "30.0", full_tank: "1", paid_edited: "1", paid: "700" } }
    assert_equal 700, @car.fill_ups.order(:odometer).last.paid
  end

  test "a mistake comes back with the form" do
    post household_fill_ups_path(@home), params: { fill_up: { vehicle_id: @car.id, filled_on: "2026-12-12", odometer: "", fuel: "95", litres: "0", unit_price: "30" } }
    assert_response :unprocessable_content
    assert_select "ul.bg-red-50 li", minimum: 1
  end

  test "edit and delete" do
    fill_up = @car.fill_ups.order(:odometer).last
    get edit_household_fill_up_path(@home, fill_up)
    assert_select "input[name='fill_up[odometer]'][value='42566']"
    assert_select "input[name='fill_up[paid]'][value='769']"
    assert_equal "", css_select("form[data-controller=fuel-form]").first["data-fuel-form-solve-value"] # saved numbers kept
    patch household_fill_up_path(@home, fill_up), params: { fill_up: { station: "Station by the river" } }
    assert_equal "Station by the river", fill_up.reload.station
    delete household_fill_up_path(@home, fill_up)
    assert_not FillUp.exists?(fill_up.id)
  end

  test "scan: the e-invoice fills in fuel, litres, price, date and the discount; the odometer is typed" do
    get scan_household_fill_ups_path(@home, vehicle_id: @car.id)
    assert_select "[data-controller=supply-scan] form[action=?]", scan_household_fill_ups_path(@home)

    # 25.0 L of 95 at 31.5 = 788, less a NT$30 coupon line (dropped by the reader) = 758
    left = "#{HEAD}:**********:1:1:1:95無鉛汽油:25:31.5:"
    post scan_household_fill_ups_path(@home), params: { vehicle_id: @car.id, left:, right: "**" }
    assert_response :success
    assert_select "input[name='fill_up[litres]'][value='25.0']"
    assert_select "input[name='fill_up[unit_price]'][value='31.5']"
    assert_select "input[name='fill_up[discount_value]'][value^='30']"
    assert_select "input[name='fill_up[discount_mode]'][value=total][checked]"
    assert_select "input[name='fill_up[invoice_no]'][value=AB12345678]"
    assert_select "[data-fuel-form-target=litresRow] summary", text: /公升數\s*掃描/
    assert_select "input[name='fill_up[paid]'][value='758']"
    assert_select "[data-fuel-form-target=priceTag][data-kind=scanned]"
    assert_equal "", css_select("form[data-controller=fuel-form]").first["data-fuel-form-solve-value"]

    post household_fill_ups_path(@home), params: { seller_tax_id: "12345678", fill_up: { vehicle_id: @car.id, filled_on: "2026-12-12", odometer: 42_950, fuel: "95", litres: "25", unit_price: "31.5",
                                                                                         discount_mode: "total", discount_value: "30", full_tank: "1", station: "River station", invoice_no: "AB12345678" } }
    assert_equal 758, @car.fill_ups.find_by!(invoice_no: "AB12345678").paid
    assert_equal "River station", @home.receipt_sellers.find_by!(tax_id: "12345678").name

    # The same invoice again is refused
    post scan_household_fill_ups_path(@home), params: { vehicle_id: @car.id, left:, right: "**" }
    assert_redirected_to household_vehicles_path(@home, view: "fill_ups")
    assert_match "已經在 12月12日 記過了", flash[:alert]
  end

  test "scan something that isn't an e-invoice" do
    post scan_household_fill_ups_path(@home), params: { vehicle_id: @car.id, left: "hello", right: "" }
    assert_redirected_to scan_household_fill_ups_path(@home, vehicle_id: @car.id)
  end

  test "a viewer can't log a fill-up" do
    sign_in_as users(:google_only)
    get new_household_fill_up_path(@home)
    assert_response :forbidden
    assert_no_difference -> { FillUp.count } do
      post household_fill_ups_path(@home), params: { fill_up: { vehicle_id: @car.id, filled_on: "2026-12-12", odometer: 42_900, fuel: "95", litres: "24", unit_price: "30" } }
    end
  end

  test "Where: your 3 most-used stations as buttons, last time's pressed; its discount and the 中油 price come in" do
    FuelPrice.create!(fuel: "95", price: 32.7, effective_on: Date.new(2026, 12, 8))
    fills = @car.fill_ups.order(:odometer).to_a
    fills[0].update!(station: "台塑 南京站", brand: "formosa", unit_price: 30.9, discount_value: nil)
    fills[1].update!(station: "福懋 內湖站", brand: "fu_mao", discount_mode: "per_litre", discount_value: 0.5, discount_kind: "會員")
    fills[2].update!(station: "福懋 內湖站", brand: "fu_mao")
    fills[3].update!(station: "全國 大直站", brand: "national")
    fills[4].update!(station: "中油 民生站", brand: "cpc", cpc_station_code: "D1234", discount_mode: "per_litre", discount_value: 0.8, discount_kind: "自助")
    get new_household_fill_up_path(@home, vehicle_id: @car.id)
    names = css_select("[data-where] button[data-station]").map { JSON.parse(it["data-station"])["name"] }
    assert_equal 3, names.size
    assert_equal "福懋 內湖站", names.first # used twice
    assert_includes names, "中油 民生站" # last time's, always there
    assert_select "[data-where] button[aria-pressed=true]", text: /中油 民生站/
    assert_select "button[data-change-station]", text: /換加油站/
    assert_select "[data-where] .border-dashed", count: 0
    assert_select "template[data-fuel-form-target=stationTemplate]"
    assert_select "input[name='fill_up[station]'][value='中油 民生站']"
    assert_select "select[name='fill_up[brand]'] option[value=cpc][selected]"
    assert_select "input[name='fill_up[cpc_station_code]'][value=D1234]"
    assert_select "input[name='fill_up[discount_value]'][value='0.8']"
    assert_select "[data-fuel-form-target=discountTag][data-kind=last]", text: "上次這站"
    assert_select "input[name='fill_up[unit_price]'][value='32.7']"
    assert_select "[data-fuel-form-target=priceTag][data-kind=list]", text: "中油牌價"
    stations = JSON.parse(css_select("form[data-controller=fuel-form]").first["data-fuel-form-stations-value"])
    assert_equal({ "mode" => "per_litre", "value" => 0.8, "kind" => "自助" }, stations["中油 民生站"]["discount"])
    assert_equal({ "95" => 30.9 }, stations["台塑 南京站"]["prices"])
    assert_nil stations["台塑 南京站"]["discount"]
    # Past discounts, one tap each, under ✎
    assert_select "[data-fuel-form-target=discountRow] button[data-discount]", minimum: 2
  end

  test "another brand: last time's price there, else 中油's tagged check; a picked 中油 station comes back with the form" do
    FuelPrice.create!(fuel: "95", price: 32.7, effective_on: Date.new(2026, 12, 8))
    last = @car.fill_ups.order(:odometer).last
    last.update!(station: "台塑 南京站", brand: "formosa", unit_price: 30.9, discount_value: nil)
    get new_household_fill_up_path(@home, vehicle_id: @car.id)
    assert_select "input[name='fill_up[unit_price]'][value='30.9']"
    assert_select "[data-fuel-form-target=priceTag][data-kind=last]"

    last.update!(price_source: "list") # not typed there: no price of its own
    get new_household_fill_up_path(@home, vehicle_id: @car.id)
    assert_select "input[name='fill_up[unit_price]'][value='32.7']"
    assert_select "[data-fuel-form-target=priceTag][data-kind=check]", text: "請確認"

    # Picked from 中油's list, then a mistake: it comes back picked
    CpcStation.create!(code: "D9999", name: "新站", self_service: true)
    get new_household_fill_up_path(@home, vehicle_id: @car.id)
    post household_fill_ups_path(@home), params: { fill_up: { vehicle_id: @car.id, filled_on: "2026-12-12", odometer: "", station: "中油 新站", brand: "cpc", cpc_station_code: "D9999", fuel: "95", paid: "500" } }
    assert_response :unprocessable_content
    assert_select "input[name='fill_up[station]'][value='中油 新站']"
  end

  test "no price stored: 中油 is asked as the form opens; when it can't be reached, a line says so and the price line opens" do
    travel_to Time.zone.local(2026, 12, 19, 12) # 中油's sample prices start on Dec 14
    prices = file_fixture("cpc/prices.json").read
    Vehicles::CpcOpenData.stub_fetcher(->(url) { url == Vehicles::CpcOpenData::PRICES_URL ? prices : nil }) do
      get new_household_fill_up_path(@home, vehicle_id: @car.id)
    end
    assert_select "input[name='fill_up[unit_price]'][value='32.7']"
    assert_select "[data-price-unavailable]", count: 0

    FuelPrice.delete_all
    get new_household_fill_up_path(@home, vehicle_id: @car.id)
    assert_select "[data-price-unavailable]", text: /暫時拿不到中油的牌價/
    assert_select "details[data-fuel-form-target=priceRow][open]"
    assert_select "[data-fuel-form-target=priceNote]", text: /還沒有牌價/
    assert_select "span", text: "這桶油"
  end

  test "中油's station list for the sheet: compact, active ones only, for members who can log" do
    CpcStation.create!(code: "D1", name: "民生站", city: "臺北市", district: "松山區", lat: 25.06, lng: 121.55, self_service: true)
    CpcStation.create!(code: "D2", name: "關了站", lat: 25.0, lng: 121.5, active: false)
    get stations_household_fill_ups_path(@home, format: :json)
    assert_response :success
    assert_equal [ [ "D1", "民生站", "臺北市松山區", 25.06, 121.55, 1 ] ], response.parsed_body
    sign_in_as users(:google_only)
    get stations_household_fill_ups_path(@home, format: :json)
    assert_response :forbidden
  end

  test "Make 98 the usual fuel: ticked under Fuel, the vehicle takes it on save; not ticked, it stays" do
    post household_fill_ups_path(@home), params: { fill_up: { vehicle_id: @car.id, filled_on: "2026-12-12", odometer: 42_900, fuel: "98", paid: "800", paid_edited: "1", unit_price: "34.7" } }
    assert_equal "95", @car.reload.fuel
    post household_fill_ups_path(@home), params: { make_usual_fuel: "1", fill_up: { vehicle_id: @car.id, filled_on: "2026-12-12", odometer: 43_200, fuel: "98", paid: "800", paid_edited: "1", unit_price: "34.7" } }
    assert_redirected_to household_vehicles_path(@home, view: "fill_ups")
    assert_equal "98", @car.reload.fuel

    other = make_vehicle(households(:parents))
    post household_fill_ups_path(@home), params: { make_usual_fuel: "1", fill_up: { vehicle_id: other.id, filled_on: "2026-12-12", odometer: 1, fuel: "92", paid: "800", paid_edited: "1", unit_price: "31" } }
    assert_response :unprocessable_content
    assert_equal "95", other.reload.fuel
  end

  test "Paid with: + New payment method is added and used" do
    get new_household_fill_up_path(@home, vehicle_id: @car.id)
    assert_select "select[name='fill_up[payment_method_id]'] option[value=new]"
    assert_difference -> { @home.payment_methods.count } do
      post household_fill_ups_path(@home), params: { fill_up: { vehicle_id: @car.id, filled_on: "2026-12-12", odometer: 42_900, fuel: "95", litres: "24",
                                                                unit_price: "30", payment_method_id: "new", full_tank: "true" },
                                                     new_payment_method: { name: "LINE Pay", kind: "e_wallet" } }
    end
    assert_equal "LINE Pay", @car.fill_ups.order(:odometer).last.payment_method.name
  end

  test "editing a top-up keeps it a top-up, and keeps who filled up" do
    top_up = @car.fill_ups.find_by!(full_tank: false)
    top_up.update!(filled_by: nil)
    get edit_household_fill_up_path(@home, top_up)
    assert_select "input[type=hidden][name='fill_up[full_tank]'][value=false]"
    patch household_fill_up_path(@home, top_up), params: { fill_up: { station: "台塑", full_tank: "false" } }
    top_up.reload
    assert_equal [ false, nil, "台塑" ], [ top_up.full_tank, top_up.filled_by, top_up.station ]
  end
end
