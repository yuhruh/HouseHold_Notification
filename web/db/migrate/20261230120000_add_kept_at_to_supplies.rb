# Supplies › All's "out a while" card: an item left unticked there (still wanted) isn't listed again
# until it runs out after this time
class AddKeptAtToSupplies < ActiveRecord::Migration[8.1]
  def change
    add_column :supplies, :kept_at, :datetime
  end
end
