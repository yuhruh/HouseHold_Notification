# When Check For Updates last found a newer version on one of the person's devices: the others update on
# their next check, at once (app_update_controller)
class AddUpdateEverywhereAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :update_everywhere_at, :datetime
  end
end
