# A spending's Note: anything the person wants to remember about it (who with, where, why), up to 500
# characters. "What for" (note) stays the short name of the row
class AddMemoToSpendings < ActiveRecord::Migration[8.1]
  def change
    add_column :spendings, :memo, :text
  end
end
