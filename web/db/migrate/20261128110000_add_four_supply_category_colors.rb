# Four more supply category colours (ten in all): navy (Earthy: Denim, Clear: Blue), berry (Berry,
# Fuchsia), brown (Mocha, Brown) and moss (Moss, Green). The keys already saved stay as they are
class AddFourSupplyCategoryColors < ActiveRecord::Migration[8.1]
  OLD = "color IN ('blue', 'teal', 'orange', 'green', 'purple', 'pink')".freeze
  NEW = "color IN ('blue', 'navy', 'purple', 'berry', 'pink', 'orange', 'brown', 'green', 'moss', 'teal')".freeze

  def up
    remove_check_constraint :supply_categories, name: "supply_categories_color"
    add_check_constraint :supply_categories, NEW, name: "supply_categories_color"
  end

  def down
    execute "UPDATE supply_categories SET color = NULL WHERE color IN ('navy', 'berry', 'brown', 'moss')"
    remove_check_constraint :supply_categories, name: "supply_categories_color"
    add_check_constraint :supply_categories, OLD, name: "supply_categories_color"
  end
end
