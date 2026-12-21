# Payment methods become each member's own: only the one who added a method sees it (Settings, every
# "Paid with" menu); on a shared bill others see "Alex's method". Each method there is now goes to the
# member of its household who used it most: their spending first, then the bills they logged, then the
# fill-ups they added; one nobody used goes to the household's owner. `auto_assigned` marks those, so
# the page can say once that they were picked for you, and Edit can give one to its real owner
class AddOwnerToPaymentMethods < ActiveRecord::Migration[8.1]
  def up
    add_reference :payment_methods, :user, foreign_key: { on_delete: :nullify }, index: true
    add_column :payment_methods, :auto_assigned, :boolean, default: false, null: false

    PaymentMethods::AssignOwners.call
  end

  def down
    remove_column :payment_methods, :auto_assigned
    remove_reference :payment_methods, :user
  end
end
