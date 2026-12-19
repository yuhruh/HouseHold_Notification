require "test_helper"

class VehiclesTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    travel_to Time.zone.local(2026, 12, 12, 12)
  end

  test "first visit: what the page is for, and one button to add a vehicle" do
    sign_in_as users(:alex)
    get household_vehicles_path(@home)
    assert_response :success
    assert_select "h1", text: "車輛" do
      assert_select "img[src*=hatchback]"
    end
    assert_select "[data-vehicles-first-visit]", text: /記錄你的汽車和機車.*記錄加油.*每公里花費.*每月油錢/m
    assert_select "[data-vehicles-first-visit] a[href=?]", new_household_vehicle_path(@home), text: /新增第一台車/
    # The tab is the page you're on, in the tab bar and the computer header, with no Soon tag
    assert_select "nav[aria-label='主要頁面'] a[aria-current=page][href=?]", household_vehicles_path(@home), text: "車輛"
    assert_select "header nav > a.bg-blue-100[aria-current=page][href=?]", household_vehicles_path(@home), text: "車輛"
  end

  test "a red car: picked on Add, its picture is red on Vehicles and on Edit; None goes back to today's" do
    sign_in_as users(:alex)
    get new_household_vehicle_path(@home)
    assert_select "fieldset legend", "顏色"
    assert_select "input[type=radio][name='vehicle[color]']", 11
    assert_select "input[type=radio][name='vehicle[color]'][value=''][checked]", 1, "None to begin with"
    assert_select "label", text: "紅色"

    post household_vehicles_path(@home), params: { vehicle: { kind: "car", brand: "Toyota", model: "Corolla Altis", color: "red", fuel: "95", start_odometer: 41_000 } }
    car = @home.vehicles.sole
    assert_equal "red", car.color
    get household_vehicles_path(@home)
    assert_select "[data-vehicle-card='#{car.id}'] img[src*='vehicles/hatchback_red']"

    get edit_household_vehicle_path(@home, car)
    assert_select "input[name='vehicle[color]'][value=red][checked]"
    assert_select "[data-vehicle-color-target=preview][src*='vehicles/hatchback_red']"
    assert_select "[data-vehicle-color-target=name]", "紅色 Corolla Altis"

    patch household_vehicle_path(@home, car), params: { vehicle: { color: "" } }
    assert_nil car.reload.color
    get household_vehicles_path(@home)
    assert_select "[data-vehicle-card='#{car.id}'] img[src*='icons/hatchback']"
  end

  test "a sedan: Body style on Add and Edit, its own picture on Vehicles; an older car is a hatchback" do
    sign_in_as users(:alex)
    get new_household_vehicle_path(@home)
    assert_select "fieldset legend", "車身"
    assert_select "input[type=radio][name='vehicle[body_style]']", 5
    assert_select "[data-body-style=rv]", text: /露營車/
    assert_select "input[name='vehicle[body_style]'][value=hatchback][checked]", 1, "Hatchback to begin with"

    post household_vehicles_path(@home), params: { vehicle: { kind: "car", body_style: "sedan", model: "Altis", color: "red", fuel: "95", start_odometer: 41_000 } }
    car = @home.vehicles.sole
    assert_equal "sedan", car.body_style
    get household_vehicles_path(@home)
    assert_select "[data-vehicle-card='#{car.id}'] img[src*='vehicles/sedan_red']"
    get edit_household_vehicle_path(@home, car)
    assert_select "input[name='vehicle[body_style]'][value=sedan][checked]"
    assert_select "[data-vehicle-color-target=preview][src*='vehicles/sedan_red']"

    patch household_vehicle_path(@home, car), params: { vehicle: { color: "blue" } }
    assert_equal %w[sedan blue], [ car.reload.body_style, car.color ], "a new color keeps the style"
    patch household_vehicle_path(@home, car), params: { vehicle: { body_style: "rv", color: "white" } }
    get household_vehicles_path(@home)
    assert_select "[data-vehicle-card='#{car.id}'] img[src*='vehicles/rv_white']"
    car.update_columns(body_style: nil, color: nil)
    get household_vehicles_path(@home)
    assert_select "[data-vehicle-card='#{car.id}'] img[src*='icons/hatchback']"
  end

  test "the Vehicles tab, header link and title show the household's own vehicle" do
    sign_in_as users(:alex)
    get household_pending_path(@home)
    assert_select "#tab-bar img[src*='icons/hatchback']"
    make_vehicle(@home, kind: "scooter", color: "yellow", nickname: "Cuxi")
    get household_pending_path(@home)
    assert_select "#tab-bar img[src*='vehicles/scooter_yellow']"
    make_vehicle(@home, body_style: "suv", color: "silver", nickname: "RAV4")
    get household_pending_path(@home)
    assert_select "#tab-bar img[src*='vehicles/suv_silver']"
    assert_select "header nav a[href='#{household_vehicles_path(@home)}'] img[src*='vehicles/suv_silver']"
    get household_vehicles_path(@home)
    assert_select "h1 img[src*='vehicles/suv_silver']"
  end

  test "Edit vehicle: Usual fuel comes right after Brand, Model and Year, with what it does" do
    sign_in_as users(:alex)
    car = make_vehicle(@home)
    get edit_household_vehicle_path(@home, car)
    assert_select "fieldset[data-usual-fuel] input[name='vehicle[fuel]'][value='95'][checked]"
    assert_select "fieldset[data-usual-fuel] p", text: /記一筆加油會先選這個/
    order = css_select("form fieldset[data-usual-fuel], form input[name='vehicle[model]'], form input[name='vehicle[nickname]']").map { it["name"] || "fuel" }
    assert_equal [ "vehicle[model]", "fuel", "vehicle[nickname]" ], order
  end

  test "the old Car address opens Vehicles" do
    sign_in_as users(:alex)
    get "/h/#{@home.id}/car"
    assert_redirected_to "/h/#{@home.id}/vehicles"
  end

  test "add a car and a scooter: Brand · Model · Year; the second car needs a nickname" do
    sign_in_as users(:alex)
    get new_household_vehicle_path(@home)
    assert_select "input[name='vehicle[kind]'][value=car][checked]"
    assert_select "label", text: "廠牌"
    assert_select "label", text: "車型"
    assert_select "label", text: "年份"
    assert_select "datalist#vehicle-brands option[value=Toyota]"

    post household_vehicles_path(@home), params: { vehicle: { kind: "car", brand: "Toyota", model: "Corolla Altis", year: 2019, plate: "abc-1234", fuel: "95", start_odometer: 41_000 } }
    assert_redirected_to household_vehicles_path(@home)
    car = @home.vehicles.sole
    assert_equal [ "Toyota", "Corolla Altis", 2019, "ABC-1234" ], [ car.brand, car.model, car.year, car.plate ]
    follow_redirect!
    assert_select ".flash, [role=status], body", text: /已新增汽車/

    post household_vehicles_path(@home), params: { vehicle: { kind: "scooter", brand: "Yamaha", model: "Cygnus Gryphus", fuel: "92", start_odometer: 11_892 } }
    assert_equal 2, @home.vehicles.count

    post household_vehicles_path(@home), params: { vehicle: { kind: "car", brand: "Toyota", model: "Corolla Altis", fuel: "95" } }
    assert_response :unprocessable_content
    assert_select "ul.bg-red-50 li", text: /暱稱/
  end

  test "picker: none with one vehicle, chips with two, a list from three" do
    sign_in_as users(:alex)
    car = make_vehicle(@home)
    get household_vehicles_path(@home)
    assert_select "[data-vehicle-picker]", 0

    scooter = make_vehicle(@home, kind: "scooter")
    get household_vehicles_path(@home)
    assert_select "[data-vehicle-picker=chips]" do
      assert_select "a[aria-current=page]", text: "全部"
      assert_select "a[href=?]", household_vehicles_path(@home, vehicle: car.id, view: "overview"), text: "汽車"
      assert_select "a[href=?]", household_vehicles_path(@home, vehicle: scooter.id, view: "overview"), text: "機車"
    end

    make_vehicle(@home, model: "Sienta", nickname: "Mom's car")
    get household_vehicles_path(@home)
    assert_select "[data-vehicle-picker=list] summary", text: /全部車輛 · 3/
    assert_select "[data-vehicle-picker=list] a", text: /Mom's car/
  end

  test "Overview, Fill-ups and Analysis, for All and for one vehicle" do
    sign_in_as users(:alex)
    car = make_vehicle(@home)
    mock_car_fill_ups(car)
    scooter = make_vehicle(@home, kind: "scooter", start_odometer: 11_892)
    fill(scooter, "2026-12-01", 12_000, 3.5, 29.2, discount: nil)
    fill(scooter, "2026-12-10", 12_304, 3.6, 29.0, discount: nil)

    get household_vehicles_path(@home)
    assert_select "[data-vehicle-card=?]", car.id.to_s do
      assert_select "a[data-log-fill-up][href=?]", new_household_fill_up_path(@home, vehicle_id: car.id), text: "+ 記一筆加油"
      assert_select "p", text: /14.6\s*km\/L/
      assert_select "a[href=?]", edit_household_vehicle_path(@home, car), text: "編輯"
    end
    assert_select "[data-vehicle-card=?] a[data-log-fill-up][href=?]", scooter.id.to_s, new_household_fill_up_path(@home, vehicle_id: scooter.id)
    assert_select "[data-vehicle-month]", text: /NT\$1,532/
    assert_select "[data-vehicle-month]", text: /上個月 NT\$1,740/
    assert_select "[data-latest-fill-ups] tbody tr", 3
    assert_select "[data-controller=chart]", 0
    assert_select "dialog[data-fill-up-way-target=dialog]"

    get household_vehicles_path(@home, view: "fill_ups")
    assert_select "[data-controller=chart]"
    assert_select "[data-fill-up-list] details#month-2026-12[open] summary", text: /2026年12月 · 全部車輛/
    # Folded months: two vehicles in a month, so no km/L; a low tank shows on the folded line
    assert_select "details#month-2026-12 [data-month-facts]", text: /km\/L/, count: 0
    assert_select "details#month-2026-11:not([open]) summary", text: /⚠ 1 筆偏低/
    assert_select "[data-fill-up-list] li", 7
    assert_select "[data-fill-up-list] li", text: /12月1日.*汽車.*14.3 km\/L.*▲ 0.3.*油價沒變，折扣比較少/m
    assert_select "[data-fill-up-list] li", text: /11月26日.*補油.*算進12月1日/m
    assert_select "[data-fill-up-list] li", text: /11月20日.*低 6%/m

    get household_vehicles_path(@home, view: "fill_ups", vehicle: scooter.id)
    assert_select "[data-fill-up-list] li", 2
    assert_select "[data-fill-up-list] summary", text: /2026年12月 · 機車/

    get household_vehicles_path(@home, view: "analysis")
    assert_select "[data-vehicle-numbers]", text: /油錢\s*NT\$1,532/
    assert_select "[data-discounts] li", text: /Credit card/
    get household_vehicles_path(@home, view: "analysis", period: "year")
    assert_select "nav a[aria-current=page]", text: "年"
  end

  test "a viewer sees everything but can't add or log" do
    car = make_vehicle(@home)
    mock_car_fill_ups(car)
    sign_in_as users(:google_only)
    get household_vehicles_path(@home)
    assert_response :success
    assert_select "[data-vehicle-card=?]", car.id.to_s
    assert_select "[data-log-fill-up]", 0
    assert_select "a[href=?]", new_household_vehicle_path(@home), 0
    get household_vehicles_path(@home, view: "fill_ups")
    assert_select "[data-fill-up-list] a", 0

    post household_vehicles_path(@home), params: { vehicle: { kind: "car", fuel: "95" } }
    assert_equal 1, @home.vehicles.count

    sign_in_as users(:newbie)
    get household_vehicles_path(@home)
    assert_response :not_found
  end

  test "archive a sold car: it leaves the list, its fill-ups stay; bring it back" do
    sign_in_as users(:alex)
    car = make_vehicle(@home)
    mock_car_fill_ups(car)
    make_vehicle(@home, kind: "scooter")
    patch archive_household_vehicle_path(@home, car)
    assert car.reload.archived?
    assert_equal 5, car.fill_ups.count
    get household_vehicles_path(@home)
    assert_select "[data-vehicle-card=?]", car.id.to_s, count: 0
    assert_select "[data-vehicle-picker=list] details summary", text: /已賣掉或封存（1）/

    patch archive_household_vehicle_path(@home, car)
    assert_not car.reload.archived?
  end

  test "English" do
    sign_in_as users(:alex)
    patch locale_path, params: { locale: "en" }
    make_vehicle(@home)
    get household_vehicles_path(@home)
    assert_select "h1", text: "Vehicles"
    assert_select "[data-vehicle-card] a[data-log-fill-up]", "+ Log a fill-up"
  end
end
