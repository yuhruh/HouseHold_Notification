# Vehicles (the Vehicles tab): the household's cars and scooters. Brand, model and year tell two cars
# apart; the nickname, when given, is what the app calls it
class CreateVehicles < ActiveRecord::Migration[8.1]
  def change
    create_table :vehicles do |t|
      t.references :household, null: false, foreign_key: true
      t.string :kind, null: false
      t.string :brand
      t.string :model
      t.integer :year
      t.string :nickname
      t.string :plate
      t.string :fuel, null: false
      t.decimal :tank_litres, precision: 6, scale: 1
      t.integer :start_odometer, null: false, default: 0
      t.integer :position, null: false, default: 0
      t.datetime :archived_at
      t.timestamps
    end
    add_check_constraint :vehicles, "kind IN ('car', 'scooter')", name: "vehicles_kind"
    add_check_constraint :vehicles, "fuel IN ('92', '95', '98', 'diesel')", name: "vehicles_fuel"
  end
end
