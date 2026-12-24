# Ledger home: the starter cards (spending, supplies, vehicles) a member turned off, kept on the account
# so every device shows the same cards
class AddDashboardHiddenToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :dashboard_hidden, :string, array: true, default: [], null: false
  end
end
