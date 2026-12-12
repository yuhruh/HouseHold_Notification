# One fill-up at the pump: the odometer then, litres and price per litre, a discount (per litre or on
# the total) and what was paid. km/L is worked out from full tank to full tank (Vehicles::Tanks)
class CreateFillUps < ActiveRecord::Migration[8.1]
  def change
    create_table :fill_ups do |t|
      t.references :household, null: false, foreign_key: true
      t.references :vehicle, null: false, foreign_key: true
      t.date :filled_on, null: false
      t.integer :odometer, null: false
      t.string :fuel, null: false
      t.decimal :litres, precision: 7, scale: 2, null: false
      t.decimal :unit_price, precision: 8, scale: 2, null: false
      t.string :discount_mode, null: false, default: "per_litre"
      t.decimal :discount_value, precision: 10, scale: 2
      t.string :discount_kind
      t.decimal :paid, precision: 12, scale: 2, null: false
      t.boolean :paid_edited, null: false, default: false
      t.string :currency, null: false, default: "TWD"
      t.boolean :full_tank, null: false, default: true
      t.boolean :missed_before, null: false, default: false
      t.string :station
      t.string :invoice_no
      t.references :payment_method, foreign_key: { on_delete: :nullify }
      t.references :filled_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :fill_ups, %i[vehicle_id odometer]
    add_index :fill_ups, %i[household_id invoice_no], unique: true, where: "invoice_no IS NOT NULL"
    add_check_constraint :fill_ups, "fuel IN ('92', '95', '98', 'diesel')", name: "fill_ups_fuel"
    add_check_constraint :fill_ups, "discount_mode IN ('per_litre', 'total')", name: "fill_ups_discount_mode"
    add_check_constraint :fill_ups, "litres > 0 AND unit_price >= 0 AND paid >= 0", name: "fill_ups_amounts"
  end
end
