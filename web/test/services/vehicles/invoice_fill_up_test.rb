require "test_helper"

class Vehicles::InvoiceFillUpTest < ActiveSupport::TestCase
  # AB12345678 · 2026-12-12 · total 0x2F6 (758) · seller 12345678
  HEAD = "AB12345678" "1151212" "1234" "000002F6" "000002F6" "00000000" "12345678" + ("x" * 24)

  setup { @home = households(:home) }

  test "which fuel an invoice line is" do
    assert_equal "95", Vehicles::InvoiceFillUp.fuel_of("95無鉛汽油")
    assert_equal "92", Vehicles::InvoiceFillUp.fuel_of("92無鉛")
    assert_equal "98", Vehicles::InvoiceFillUp.fuel_of("98 Unleaded")
    assert_equal "diesel", Vehicles::InvoiceFillUp.fuel_of("超級柴油")
    assert_nil Vehicles::InvoiceFillUp.fuel_of("礦泉水 950ml")
  end

  test "fuel, litres and price from the fuel line; paid is the total; the discount is what's missing from the total; the station from a saved seller" do
    @home.receipt_sellers.create!(tax_id: "12345678", name: "River station", skip: true)
    result = Vehicles::InvoiceFillUp.call(@home, "#{HEAD}:**********:1:1:1:95無鉛汽油:25:31.5:", "**")
    assert result.ok?
    assert_equal({ filled_on: Date.new(2026, 12, 12), invoice_no: "AB12345678", station: "River station", fuel: "95", litres: 25, unit_price: 31.5,
                   discount_mode: "total", discount_value: 30, paid: 758, paid_edited: true }, result.attributes)
    assert_equal %i[filled_on station fuel litres unit_price paid discount_value], result.scanned
  end

  test "an invoice already on a fill-up, one with no fuel, and something else" do
    car = make_vehicle(@home)
    fill(car, "2026-12-01", 42_000, 20, 30, invoice_no: "AB12345678")
    assert_equal :duplicate, Vehicles::InvoiceFillUp.call(@home, "#{HEAD}:**********:1:1:1:95無鉛汽油:25:31.5:", "**").error

    other = HEAD.sub("AB12345678", "CD12345678")
    result = Vehicles::InvoiceFillUp.call(@home, "#{other}:**********:1:1:1:洗車:1:758:", "**")
    assert_equal :no_fuel, result.error
    assert_equal 758, result.attributes[:paid]

    assert_equal :invalid, Vehicles::InvoiceFillUp.call(@home, "hello", "").error
  end
end
