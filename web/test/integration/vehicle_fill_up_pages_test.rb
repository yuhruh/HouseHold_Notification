require "test_helper"

# Vehicles › Fill-ups, a year a page: each month folded into one line but the newest, the years above and
# under the list, a spend bar's month opening its year with that month open
class VehicleFillUpPagesTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.zone.local(2026, 12, 13, 12)
    @home = households(:home)
    @car = make_vehicle(@home)
    # 70 fill-ups, 6 days apart: Dec 12 2026 back to Aug 2025
    70.times { |i| fill(@car, (Date.new(2026, 12, 12) - 6 * i).iso8601, 48_000 - 300 * i, 20.0 + i % 5, 30.0) }
    sign_in_as users(:alex)
  end

  def rows = css_select("[data-fill-up-list] li")
  def this_year = FillUp.where(filled_on: Date.new(2026).all_year)

  test "this year to start, this month open and the rest folded" do
    get household_vehicles_path(@home, view: "fill_ups")
    assert_equal this_year.count, rows.size
    assert_select "[data-fill-up-pages]", count: 2
    assert_select "[data-fill-up-pages] p", text: /2026 年 · #{this_year.count} 筆 · NT\$/
    assert_select "[data-fill-up-pages] [aria-current=page]", text: "2026"
    assert_select "[data-fill-up-pages] a[rel=next]", text: "較早 ›"
    assert_select "details[data-month]", count: 12
    assert_select "details[data-month][open]", count: 1
    assert_select "details#month-2026-12[open]"
    assert_select "select#fill_ups_per", count: 0
  end

  test "a folded month's line: how many, litres, average km/L, low tanks and the total" do
    get household_vehicles_path(@home, view: "fill_ups")
    august = this_year.where(filled_on: Date.new(2026, 8, 1)..Date.new(2026, 8, 31))
    assert_select "details#month-2026-08:not([open]) summary" do
      assert_select "[data-month-facts]", text: /#{august.count} 筆 · #{format('%.1f', august.sum(:litres))} 公升 · 平均 [\d.]+ km\/L/
      assert_select "b", text: "NT$#{august.sum(:paid).round.to_i.to_fs(:delimited)}"
    end
  end

  test "an earlier year: every month folded" do
    get household_vehicles_path(@home, view: "fill_ups", year: 2025)
    assert_equal FillUp.where(filled_on: Date.new(2025).all_year).count, rows.size
    assert_select "[data-fill-up-pages] [aria-current=page]", text: "2025"
    assert_select "[data-fill-up-pages] a[rel=prev]", text: "‹ 較新"
    assert_select "details[data-month][open]", count: 0
  end

  test "a spend bar's month opens its year with that month open" do
    get household_vehicles_path(@home, view: "fill_ups", month: "2025-10")
    assert_select "[data-fill-up-pages] [aria-current=page]", text: "2025"
    assert_select "details[data-month][open]", count: 1
    assert_select "details#month-2025-10[open]"
  end

  test "the year links keep the vehicle; with one year there are none under the list" do
    get household_vehicles_path(@home, view: "fill_ups", vehicle: @car.id)
    assert_select "[data-fill-up-pages] a[href*='vehicle=#{@car.id}'][href*='year=2025']"

    FillUp.where(filled_on: ...Date.new(2026, 1, 1)).delete_all
    get household_vehicles_path(@home, view: "fill_ups")
    assert_select "[data-fill-up-pages]", count: 1
    assert_select "[data-fill-up-pages] nav", count: 0
  end

  test "no fill-up this month: the newest month is open" do
    FillUp.where(filled_on: Date.new(2026, 12, 1)..).delete_all
    get household_vehicles_path(@home, view: "fill_ups")
    assert_select "details[data-month][open]", count: 1
    assert_select "details#month-2026-11[open]"
  end
end
