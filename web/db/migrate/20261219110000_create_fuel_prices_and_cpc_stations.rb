# 中油's open data, shared by every household: the weekly list price of each fuel (stored by the date
# it starts, so a fill-up takes the price of its own day) and its station list, for the station search
class CreateFuelPricesAndCpcStations < ActiveRecord::Migration[8.1]
  def change
    create_table :fuel_prices do |t|
      t.string :fuel, null: false
      t.decimal :price, precision: 6, scale: 2, null: false
      t.date :effective_on, null: false
      t.string :source, null: false, default: "cpc"
      t.timestamps
    end
    add_index :fuel_prices, %i[fuel effective_on source], unique: true

    create_table :cpc_stations do |t|
      t.string :code, null: false
      t.string :name, null: false
      t.string :category
      t.string :city
      t.string :district
      t.string :address
      t.decimal :lat, precision: 10, scale: 6
      t.decimal :lng, precision: 10, scale: 6
      t.boolean :self_service, null: false, default: false
      t.string :fuels, array: true, null: false, default: []
      t.boolean :active, null: false, default: true
      t.timestamps
    end
    add_index :cpc_stations, :code, unique: true
  end
end
