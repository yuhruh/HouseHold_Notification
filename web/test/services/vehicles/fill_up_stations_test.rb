require "test_helper"

class Vehicles::FillUpStationsTest < ActiveSupport::TestCase
  setup do
    @home = households(:home)
    travel_to Time.zone.local(2026, 12, 12, 12)
    @car = make_vehicle(@home)
    @fills = mock_car_fill_ups(@car)
  end

  test "per station, case and spaces aside: last brand, code, discount, typed prices; 中油 self-service from its list" do
    CpcStation.create!(code: "D1", name: "民生站", self_service: true)
    @fills[0].update!(station: "中油 民生站", brand: "cpc", cpc_station_code: "D1", discount_value: nil)
    @fills[1].update!(station: "中油  民生站 ", discount_mode: "per_litre", discount_value: 0.8, discount_kind: "自助", price_source: "list")
    info = Vehicles::FillUpStations.new(@home).info["中油 民生站"]
    assert_equal [ "cpc", "D1", true, { mode: "per_litre", value: 0.8, kind: "自助" } ], info.values_at(:brand, :code, :self_service, :discount)
    assert_equal({ "95" => 30.5 }, info[:prices]) # the typed one only
  end

  test "buttons: the 3 used most in a year, ties by the latest; the current station always among them; not the one being edited" do
    @fills[0].update!(station: "A")
    @fills[1].update!(station: "B")
    @fills[2].update!(station: "B")
    @fills[3].update!(station: "C")
    @fills[4].update!(station: "D")
    stations = Vehicles::FillUpStations.new(@home)
    assert_equal %w[B D C], stations.buttons.pluck(:name)
    assert_equal %w[B D A], stations.buttons("a").pluck(:name)
    assert_equal %w[B C A], Vehicles::FillUpStations.new(@home, except: @fills[4]).buttons.pluck(:name)
  end

  test "past discounts, latest first, each once" do
    @fills[1].update!(discount_mode: "per_litre", discount_value: 0.8, discount_kind: "自助")
    @fills[3].update!(discount_mode: "per_litre", discount_value: 0.8, discount_kind: "自助")
    assert_equal [ { mode: "per_litre", value: 1.0, kind: "Credit card" }, { mode: "per_litre", value: 0.8, kind: "自助" }, { mode: "total", value: 10.0, kind: "Station app" } ],
                 Vehicles::FillUpStations.new(@home).past_discounts
  end
end
