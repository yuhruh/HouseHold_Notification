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

  test "type a fill-up: you filled up, today, the car's fuel; paid is worked out" do
    get new_household_fill_up_path(@home, vehicle_id: @car.id)
    assert_response :success
    assert_select "form[data-controller=fuel-form]"
    assert_select "input[name='fill_up[filled_on]'][value='2026-12-12']"
    assert_select "input[name='fill_up[fuel]'][value='95'][checked]"
    # Litres, price and Total as three cards first, Paid right under them; no Filled to full, no Filled up by
    assert_equal %w[fill_up[litres] fill_up[unit_price] fill_up[typed_total]], css_select("[data-amounts] input").map { it["name"] }
    assert_select "[data-amounts] + p + p + section[data-paid-card]"
    assert_select "input[type=checkbox][name='fill_up[full_tank]']", count: 0
    assert_select "input[type=hidden][name='fill_up[full_tank]'][value=true]"
    assert_select "select[name='fill_up[filled_by_id]']", count: 0
    vehicles = JSON.parse(css_select("form[data-controller=fuel-form]").first["data-fuel-form-vehicles-value"])
    assert_equal({ "last" => 42_566, "full" => 42_566, "since" => 0.0, "since_paid" => 0.0, "tank" => nil, "fuel" => "95" }, vehicles[@car.id.to_s])

    post household_fill_ups_path(@home), params: { fill_up: { vehicle_id: @car.id, filled_on: "2026-12-12", odometer: 42_900, fuel: "95", litres: "24.0",
                                                              unit_price: "30.0", discount_mode: "per_litre", discount_value: "1", discount_kind: "credit card",
                                                              full_tank: "true", paid_edited: "0", paid: "" } }
    assert_redirected_to household_vehicles_path(@home, view: "fill_ups")
    fill_up = @car.fill_ups.order(:odometer).last
    assert_equal [ 720, 696, "Credit card", users(:alex), users(:alex) ], [ fill_up.pump_total, fill_up.paid, fill_up.discount_kind, fill_up.filled_by, fill_up.created_by ]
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
    assert_select "label", text: /公升數\s*掃描/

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

  test "Total + price: the litres are worked out on save, without JavaScript too; Total + litres: the price" do
    post household_fill_ups_path(@home), params: { fill_up: { vehicle_id: @car.id, filled_on: "2026-12-12", odometer: 42_900, fuel: "95", litres: "",
                                                              unit_price: "31.2", typed_total: "1098", full_tank: "true" } }
    fill_up = @car.fill_ups.order(:odometer).last
    assert_equal [ 35.19, 1098, users(:alex) ], [ fill_up.litres.to_f, fill_up.pump_total, fill_up.filled_by ]

    post household_fill_ups_path(@home), params: { fill_up: { vehicle_id: @car.id, filled_on: "2026-12-12", odometer: 43_200, fuel: "95", litres: "35.19",
                                                              unit_price: "", typed_total: "1098", full_tank: "true" } }
    assert_equal 31.2, @car.fill_ups.order(:odometer).last.unit_price.to_f
  end

  test "the station's discount: last time's at the same station and self-service, filled in for you to check" do
    @car.fill_ups.order(:odometer).last.update!(station: "中油 民生站", self_service: true, discount_mode: "per_litre", discount_value: 0.8, discount_kind: "自助")
    get new_household_fill_up_path(@home, vehicle_id: @car.id)
    assert_select "input[name='fill_up[station]'][value='中油 民生站']"
    assert_select "input[type=checkbox][name='fill_up[self_service]'][checked]"
    assert_select "input[name='fill_up[discount_value]'][value='0.8']"
    assert_select "fieldset[data-auto] [data-fuel-form-target=stationNote]:not([hidden])", text: /中油 民生站 · 自助/
    stations = JSON.parse(css_select("form[data-controller=fuel-form]").first["data-fuel-form-stations-value"])
    assert_equal({ "mode" => "per_litre", "value" => 0.8, "kind" => "自助" }, stations["中油 民生站|1"])
    assert_nil stations["中油 民生站|0"]

    # Another station's last fill-up had no discount: nothing is filled in
    @car.fill_ups.order(:odometer).last.update!(station: "台塑", self_service: false, discount_value: nil)
    get new_household_fill_up_path(@home, vehicle_id: @car.id)
    assert_select "input[name='fill_up[discount_value]']:not([value])"
    assert_select "[data-fuel-form-target=stationNote][hidden]"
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
