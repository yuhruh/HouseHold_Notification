require "test_helper"

# Vehicles › Fill-ups, a page at a time: 20 to start, 10 / 50 / 100 / Custom… remembered on the device,
# the pages above and under the list, a month carrying on to the next page, and a spend bar's month
class VehicleFillUpPagesTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.zone.local(2026, 12, 13, 12)
    @home = households(:home)
    @car = make_vehicle(@home)
    # 25 fill-ups, 6 days apart: Dec 12 back to Jul 8. August has 5: 2 end page 1, 3 start page 2
    25.times { |i| fill(@car, (Date.new(2026, 12, 12) - 6 * i).iso8601, 48_000 - 300 * i, 20.0 + i % 5, 30.0) }
    sign_in_as users(:alex)
  end

  def rows = css_select("[data-fill-up-list] li")

  test "20 a page to start, with the pages above and under the list" do
    get household_vehicles_path(@home, view: "fill_ups")
    assert_equal 20, rows.size
    assert_select "[data-fill-up-pages]", count: 2, text: /第 1–20 筆，共 25 筆/
    assert_select "[data-fill-up-pages] [aria-current=page]", text: "1"
    assert_select "select#fill_ups_per option[selected]", text: "每頁 20 筆"
    assert_select "[data-fill-ups-earlier]", count: 0
    assert_select "[data-continued]", count: 0

    get household_vehicles_path(@home, view: "fill_ups", page: 2)
    assert_equal 5, rows.size
    assert_select "[data-fill-up-pages]", count: 2, text: /第 21–25 筆，共 25 筆/
  end

  test "a month split across two pages: (continued), and the whole month's total on both" do
    get household_vehicles_path(@home, view: "fill_ups")
    total = css_select("#month-2026-08 span").last.text
    get household_vehicles_path(@home, view: "fill_ups", page: 2)
    assert_select "#month-2026-08 [data-continued]", text: "（續）"
    assert_equal total, css_select("#month-2026-08 > span").last.text
    assert_equal FillUp.where(filled_on: Date.new(2026, 8, 1)..Date.new(2026, 8, 31)).count, 5
  end

  test "10 / 50 / 100 / a custom number, remembered on this device; nonsense is ignored" do
    get household_vehicles_path(@home, view: "fill_ups", per: 10)
    assert_equal 10, rows.size
    get household_vehicles_path(@home, view: "fill_ups")
    assert_equal 10, rows.size, "remembered"
    assert_select "[data-fill-up-pages]", text: /共 25 筆.*3/m

    get household_vehicles_path(@home, view: "fill_ups", per: "custom", per_custom: 7)
    assert_equal 7, rows.size
    assert_select "select#fill_ups_per option[selected]", text: "自訂…"

    get household_vehicles_path(@home, view: "fill_ups", per: 9999)
    assert_equal 7, rows.size
  end

  test "a spend bar's month opens the page that month starts on" do
    get household_vehicles_path(@home, view: "fill_ups", per: 10)
    get household_vehicles_path(@home, view: "fill_ups", month: "2026-08")
    assert_select "[data-fill-up-pages] [aria-current=page]", text: "2"
    assert_select "#month-2026-08"
  end

  test "the page links keep the vehicle; with one page there are none and no per-page menu" do
    get household_vehicles_path(@home, view: "fill_ups", vehicle: @car.id)
    assert_select "[data-fill-up-pages] a[href*='vehicle=#{@car.id}'][href*='page=2']"

    FillUp.where(filled_on: ...Date.new(2026, 11, 1)).delete_all
    get household_vehicles_path(@home, view: "fill_ups")
    assert_select "[data-fill-up-pages]", count: 0
    assert_select "select#fill_ups_per", count: 0
  end
end
