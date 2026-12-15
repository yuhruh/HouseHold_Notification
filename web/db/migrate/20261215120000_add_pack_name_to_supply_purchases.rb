# What each product comes in: a pack, a box or a bag (Supply::PACKS). One item can hold packs of 4
# and a box of 40, so the word goes with the product's size on its purchases and old prices, not on
# the item. Empty: the item's own word. `pieces_declined_at`: "Keep packs and boxes" on the item
# page's question about counting in pieces, so it isn't asked again
class AddPackNameToSupplyPurchases < ActiveRecord::Migration[8.1]
  def change
    add_column :supply_purchases, :pack_name, :string
    add_column :supply_prices, :pack_name, :string
    add_check_constraint :supply_purchases, "pack_name IS NULL OR pack_name IN ('pack', 'box', 'bag')", name: "supply_purchases_pack_name"
    add_check_constraint :supply_prices, "pack_name IS NULL OR pack_name IN ('pack', 'box', 'bag')", name: "supply_prices_pack_name"
    add_column :supplies, :pieces_declined_at, :datetime
  end
end
