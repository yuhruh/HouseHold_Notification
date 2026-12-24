# Bills To Pay › ✓ Paid Automatically: the auto-paid bills each member closed with ✕ Got It
class AddAutopaySeenToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :autopay_seen, :bigint, array: true, default: [], null: false
  end
end
