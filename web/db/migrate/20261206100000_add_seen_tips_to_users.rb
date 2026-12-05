# The tips someone has already been shown (the first time they reach a spot: New, −1, Record Payment…),
# so each shows once per person on any device. The ? in the header shows a page's tips again any time
class AddSeenTipsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :seen_tips, :string, array: true, default: [], null: false
  end
end
