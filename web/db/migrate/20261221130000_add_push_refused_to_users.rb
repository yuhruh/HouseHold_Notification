# The last time the server turned down a browser's push subscription for this member (its push service
# wasn't one the app knows), and on what device ("Android · Chrome"), so the owner's "wasn't delivered"
# line says they tried, instead of "no device has notifications enabled". Cleared when one is saved
class AddPushRefusedToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :push_refused_at, :datetime
    add_column :users, :push_refused_device, :string
  end
end
