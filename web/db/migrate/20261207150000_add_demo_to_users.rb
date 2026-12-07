# The shared demo account (bin/rails demo:create): its sign-in is published, so DemoGuard keeps it
# from locking others out, reaching outside the app or storing files
class AddDemoToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :demo, :boolean, default: false, null: false
  end
end
