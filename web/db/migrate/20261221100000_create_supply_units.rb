# A household's own units ("tablets", "drops"), added from Edit item › Counted in or "It comes in …
# of [unit]". An item, purchase or old price names one as "u<id>" in place of a built-in word.
# More built-in units too: tablet, capsule, sachet, sheet, tube, pair
class CreateSupplyUnits < ActiveRecord::Migration[8.1]
  BUILT_IN = %w[piece roll bottle can pack box bag tablet capsule sachet sheet tube pair].freeze
  INSIDE = %w[piece roll bottle can tablet capsule sachet sheet tube pair].freeze
  OLD_BUILT_IN = %w[piece roll bottle can pack box bag].freeze
  OLD_INSIDE = %w[piece roll bottle can].freeze
  CUSTOM = "'^u[0-9]+$'"

  def up
    create_table :supply_units do |t|
      t.references :household, null: false, foreign_key: true
      t.string :one, null: false
      t.string :other, null: false
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :supply_units, "household_id, lower(one)", unique: true, name: "index_supply_units_on_household_and_one"

    remove_check_constraint :supplies, name: "supplies_unit"
    add_check_constraint :supplies, "unit IN (#{list(BUILT_IN)}) OR unit ~ #{CUSTOM}", name: "supplies_unit"
    %i[supply_purchases supply_prices].each do |table|
      remove_check_constraint table, name: "#{table}_pack_unit"
      add_check_constraint table, "pack_unit IS NULL OR pack_unit IN (#{list(INSIDE)}) OR pack_unit ~ #{CUSTOM}", name: "#{table}_pack_unit"
    end

    # "Used 1 box" as the main button (counted in pieces, one box size); the open box: opened a new one
    # (a full box counts as open at this count), or "Not yet" (and the one reminder that follows it)
    add_column :supplies, :used_takes_pack, :boolean, default: false, null: false
    add_column :supplies, :box_opened_at, :datetime
    add_column :supplies, :box_later_at, :datetime
    add_column :supplies, :box_reminded_at, :datetime
  end

  def down
    remove_column :supplies, :used_takes_pack
    remove_column :supplies, :box_opened_at
    remove_column :supplies, :box_later_at
    remove_column :supplies, :box_reminded_at
    remove_check_constraint :supplies, name: "supplies_unit"
    add_check_constraint :supplies, "unit IN (#{list(OLD_BUILT_IN)})", name: "supplies_unit"
    %i[supply_purchases supply_prices].each do |table|
      remove_check_constraint table, name: "#{table}_pack_unit"
      add_check_constraint table, "pack_unit IS NULL OR pack_unit IN (#{list(OLD_INSIDE)})", name: "#{table}_pack_unit"
    end
    drop_table :supply_units
  end

  private

  def list(words) = words.map { "'#{it}'" }.join(", ")
end
