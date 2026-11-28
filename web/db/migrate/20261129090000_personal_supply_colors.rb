# Supply category colours per person. The palette (Earthy or Clear) moves from the household to each
# person and applies in every household they're in; whoever was in a ledger that had switched to Clear
# keeps Clear. Anyone, viewers too, can give a category their own colour, which only they see; the
# category's colour (set by owners and co-owners) is what everyone else sees
class PersonalSupplyColors < ActiveRecord::Migration[8.1]
  COLORS = "color IN ('blue', 'navy', 'purple', 'berry', 'pink', 'orange', 'brown', 'green', 'moss', 'teal')".freeze

  def up
    add_column :users, :supply_palette, :string, default: "earthy", null: false
    add_check_constraint :users, "supply_palette IN ('earthy', 'clear')", name: "users_supply_palette"
    execute <<~SQL
      UPDATE users SET supply_palette = 'clear' WHERE id IN (
        SELECT memberships.user_id FROM memberships JOIN households ON households.id = memberships.household_id
        WHERE households.supply_palette = 'clear')
    SQL
    remove_check_constraint :households, name: "households_supply_palette"
    remove_column :households, :supply_palette

    create_table :supply_category_colors do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :supply_category, null: false, foreign_key: { on_delete: :cascade }
      t.string :color, null: false
      t.timestamps
      t.index %i[user_id supply_category_id], unique: true
      t.check_constraint COLORS, name: "supply_category_colors_color"
    end
  end

  def down
    drop_table :supply_category_colors
    add_column :households, :supply_palette, :string, default: "earthy", null: false
    add_check_constraint :households, "supply_palette IN ('earthy', 'clear')", name: "households_supply_palette"
    remove_check_constraint :users, name: "users_supply_palette"
    remove_column :users, :supply_palette
  end
end
