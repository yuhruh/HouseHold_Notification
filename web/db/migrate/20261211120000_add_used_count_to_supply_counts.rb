# "Used 1 bottle ▾" can log several at once (Used 3): how many a Used tap took. Every earlier one took 1
class AddUsedCountToSupplyCounts < ActiveRecord::Migration[8.1]
  def change
    add_column :supply_counts, :used_count, :integer, default: 1, null: false
  end
end
