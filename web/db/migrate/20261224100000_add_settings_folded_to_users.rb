# Ledger settings menu: the groups a member folded (ledger, bills, accounts, data), kept on the account
# so every device opens the menu the same way
class AddSettingsFoldedToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :settings_folded, :string, array: true, default: [], null: false
  end
end
