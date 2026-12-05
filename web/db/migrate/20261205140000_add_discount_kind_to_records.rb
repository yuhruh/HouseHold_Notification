# What kind of discount it was (LINE Points, Pi 幣, 全支付…), optional. Picked from the kinds used before,
# filled in from the payment method's last one; blank = no kind
class AddDiscountKindToRecords < ActiveRecord::Migration[8.1]
  def change
    add_column :records, :discount_kind, :string
  end
end
