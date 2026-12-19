# Where a fill-up was made (the brand, and the 中油 station when it's one) and where its price per litre
# came from: 中油's list price, typed, scanned from the e-invoice or imported. Old fill-ups get their
# brand from the start of the station's name (中油…, 台塑…); their price counts as typed
class AddBrandAndPriceSourceToFillUps < ActiveRecord::Migration[8.1]
  PREFIXES = { "cpc" => %w[中油 台灣中油 cpc], "formosa" => %w[台塑 台塑石化 formosa], "national" => %w[全國],
               "fu_mao" => %w[福懋], "taiya" => %w[台亞], "shanlong" => %w[山隆], "beiji" => %w[北基],
               "uni_president" => %w[統一精工 統一], "taisugar" => %w[台糖] }.freeze

  def up
    add_column :fill_ups, :brand, :string
    add_column :fill_ups, :cpc_station_code, :string
    add_column :fill_ups, :price_source, :string, null: false, default: "typed"
    execute "UPDATE fill_ups SET price_source = 'imported' WHERE fill_up_import_id IS NOT NULL"
    execute "UPDATE fill_ups SET price_source = 'scanned' WHERE invoice_no IS NOT NULL AND fill_up_import_id IS NULL"
    PREFIXES.each do |brand, prefixes|
      prefixes.each do |prefix|
        execute "UPDATE fill_ups SET brand = #{quote(brand)} WHERE brand IS NULL AND LOWER(TRIM(station)) LIKE #{quote("#{prefix.downcase}%")}"
      end
    end
  end

  def down
    remove_column :fill_ups, :brand
    remove_column :fill_ups, :cpc_station_code
    remove_column :fill_ups, :price_source
  end

  private

  def quote(value) = connection.quote(value)
end
