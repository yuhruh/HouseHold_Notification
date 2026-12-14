# An item counted in pieces though it is bought in packs, boxes or bags (Supplies::CountBy): the word
# for those, so the item page can say "20 pieces · 5 packs" and switching back knows what it was
class AddPackedInToSupplies < ActiveRecord::Migration[8.1]
  def change
    add_column :supplies, :packed_in, :string
  end
end
