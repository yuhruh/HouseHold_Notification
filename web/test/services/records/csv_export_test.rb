require "test_helper"

class Records::CsvExportTest < ActiveSupport::TestCase
  setup do
    @home = households(:home)
    Categories::Seed.call(@home)
    @user = users(:alex)
  end

  def import(csv)
    preview, failed = Imports::Planner.new(household: @home, user: @user, csv:, filename: "x.csv", today: Date.new(2026, 10, 18)).call
    assert_nil failed, failed&.error_rows&.map(&:errors).inspect
    preview
  end

  test "an export of imported records re-imports with nothing new and nothing changed" do
    Imports::Commit.call(import(file_fixture("sheet_sample.csv").read), user: @user)
    csv = Records::CsvExport.new(@home.records.to_a).to_csv
    preview = import(csv)
    assert_equal({ "unchanged" => 12 }, preview.rows.group_by { |r| r["kind"] }.transform_values(&:size))
    assert_includes csv.lines.first, "74527"
  end

  test "records entered in the app export with an app- ID and USD amounts keep their currency" do
    water = @home.categories.find_by!(name_zh: "水費")
    record = @home.records.create!(record_type: "expense", category: water, period: Period.parse(2025, "12月-1月"),
      currency: "USD", amount_required: 12.5, amount_paid: 12.5, paid_on: Date.new(2026, 1, 3))
    row = CSV.parse(Records::CsvExport.new([ record ]).to_csv)[2]
    assert_equal [ "app-#{record.record_no}", "TRUE", "Expense", "2025", "12月-1月", "水費" ], row.first(6)
    assert_equal [ "US$12.5", "US$12.5", nil, nil, "2026/1/3" ], row[7, 5]
  end

  test "records entered in the app round-trip by their app- ID instead of being imported twice" do
    water = @home.categories.find_by!(name_zh: "水費")
    record = @home.records.create!(record_type: "expense", category: water, period: Period.parse(2026, "3月-4月"), amount_required: 600)
    csv = Records::CsvExport.new([ record ]).to_csv
    assert_equal "unchanged", import(csv).rows.sole["kind"]

    preview = import(csv.sub(",600,", ",650,"))
    row = preview.rows.sole
    assert_equal [ "update", record.id ], row.values_at("kind", "record_id")
    assert_equal [ [ "amount_required", "600.0", "650.0" ] ], row["fields"].map { |f| f.values_at("field", "base", "sheet") }
    Imports::Commit.call(preview, user: @user)
    assert_equal BigDecimal("650"), record.reload.amount_required
    assert_equal 1, @home.records.count
  end

  test "a bill paid with a card discount exports Discount, keeps Paid as the total and re-imports as paid in full" do
    water = @home.categories.find_by!(name_zh: "水費")
    record = @home.records.create!(record_type: "expense", category: water, period: Period.parse(2026, "10月-11月"),
      amount_required: 550, amount_paid: 450, amount_discount: 100, paid_on: Date.new(2026, 10, 5))
    csv = Records::CsvExport.new([ record ]).to_csv
    rows = CSV.parse(csv)
    assert_equal [ "Total", "450" ], rows[0][1, 2]
    assert_equal [ "Required", "Paid", "Discount", "Discount Kind" ], rows[1][7, 4]
    assert_equal [ "TRUE", "550", "450", "100" ], [ rows[2][1], *rows[2][7, 3] ]
    assert_equal "unchanged", import(csv).rows.sole["kind"]

    # The sheet takes the discount off: the update says so, and the bill is then partly paid
    preview = import(csv.sub(",450,100,", ",450,,"))
    assert_equal [ [ "amount_discount", "100.0", nil ] ], preview.rows.sole["fields"].map { |f| f.values_at("field", "base", "sheet") }
    Imports::Commit.call(preview, user: @user)
    assert_nil record.reload.amount_discount
    assert_not record.settled
  end

  test "a cell a spreadsheet would run as a formula is quoted, and imports back unchanged" do
    water = @home.categories.find_by!(name_zh: "水費")
    record = @home.records.create!(record_type: "expense", category: water, period: Period.parse(2026, "3月"), amount_required: 600, details: "=HYPERLINK(1)", payment_note: "+886")
    csv = Records::CsvExport.new([ record ]).to_csv
    row = CSV.parse(csv)[2]
    assert_equal [ "'=HYPERLINK(1)", "'+886" ], [ row[6], row[12] ]
    assert_equal "unchanged", import("\uFEFF#{csv}").rows.sole["kind"]
  end

  test "a discount kind exports in Discount Kind and round-trips; a sheet can change it" do
    water = @home.categories.find_by!(name_zh: "水費")
    record = @home.records.create!(record_type: "expense", category: water, period: Period.parse(2026, "10月-11月"),
      amount_required: 550, amount_paid: 450, amount_discount: 100, discount_kind: "LINE Points", paid_on: Date.new(2026, 10, 5))
    csv = Records::CsvExport.new([ record ]).to_csv
    assert_equal [ "100", "LINE Points" ], CSV.parse(csv)[2][9, 2]
    assert_equal "unchanged", import(csv).rows.sole["kind"]

    preview = import(csv.sub(",LINE Points,", ",Pi 幣,"))
    assert_equal [ [ "discount_kind", "LINE Points", "Pi 幣" ] ], preview.rows.sole["fields"].map { |f| f.values_at("field", "base", "sheet") }
    Imports::Commit.call(preview, user: @user)
    assert_equal "Pi 幣", record.reload.discount_kind
  end
end
