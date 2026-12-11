require "test_helper"

class CarTest < ActionDispatch::IntegrationTest
  setup { @home = households(:home) }

  test "Car is under construction: a banner, then a faded preview tagged Sample, and buttons that are off" do
    sign_in_as users(:alex)
    get household_car_path(@home)

    assert_response :success
    assert_select "h1", text: "汽車" do
      assert_select "img[src*=car]"
    end
    assert_select "[data-car-building]", text: /施工中.*範例數字做的預覽/m
    assert_select "[data-car-building] img[src*=under_construction]"
    assert_select "[data-car-preview][inert][aria-label=?]", "預覽，數字是範例" do
      assert_select "section", 3
      assert_select "section h2", text: /範例/, count: 3
      assert_select "section", text: /下次保養.*換機油/m
      assert_select "section", text: /里程.*42,180 公里/m
      assert_select "section h2 img[src*=odometer_gauge]", 1
      assert_select "section li", 2
    end
    assert_select "main button[disabled]", 2
    assert_select "main button[disabled]", text: /記錄里程 · 即將推出/
    assert_select "main form", 0, "nothing on the page saves yet"
    # The tab is the page you're on, in the tab bar and in the computer header
    assert_select "nav[aria-label='主要頁面'] a[aria-current=page][href=?]", household_car_path(@home), text: /汽車.*即將推出/m
    assert_select "header nav > a.bg-blue-100[aria-current=page][href=?]", household_car_path(@home), text: /汽車.*即將推出/m
  end

  test "a viewer sees it too; other households' Car is not found" do
    sign_in_as users(:google_only)
    get household_car_path(@home)
    assert_response :success

    sign_in_as users(:newbie)
    get household_car_path(@home)
    assert_response :not_found
  end

  test "English" do
    sign_in_as users(:alex)
    patch locale_path, params: { locale: "en" }
    get household_car_path(@home)

    assert_select "h1", text: "Car"
    assert_select "[data-car-building]", text: /Under construction/
    assert_select "main button[disabled]", text: /Add service · Soon/
  end
end
