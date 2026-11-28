# Supply category colours: categories that belong together (Face Wash, Shampoo, Body Wash) share one,
# and the All tab groups its filter chips by it. NULL is "no colour yet" (grey). The six starting
# categories get one each; "Other" stays grey. Each ledger picks the palette the six colours are
# drawn from: Earthy (muted, the default) or Clear (brighter)
class AddSupplyCategoryColors < ActiveRecord::Migration[8.1]
  def up
    add_column :supply_categories, :color, :string
    add_check_constraint :supply_categories, "color IN ('blue', 'teal', 'orange', 'green', 'purple', 'pink')", name: "supply_categories_color"
    execute <<~SQL
      UPDATE supply_categories SET color = CASE key
        WHEN 'toiletries' THEN 'blue' WHEN 'cleaning' THEN 'teal' WHEN 'kitchen' THEN 'orange'
        WHEN 'food_drink' THEN 'green' WHEN 'health' THEN 'pink' END
      WHERE key IN ('toiletries', 'cleaning', 'kitchen', 'food_drink', 'health')
    SQL

    add_column :households, :supply_palette, :string, default: "earthy", null: false
    add_check_constraint :households, "supply_palette IN ('earthy', 'clear')", name: "households_supply_palette"
  end

  def down
    remove_check_constraint :households, name: "households_supply_palette"
    remove_column :households, :supply_palette
    remove_check_constraint :supply_categories, name: "supply_categories_color"
    remove_column :supply_categories, :color
  end
end
