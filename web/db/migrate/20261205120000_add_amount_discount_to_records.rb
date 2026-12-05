# A card discount or bonus taken off a bill when it's paid (NT$550 bill, NT$100 off, NT$450 paid). The bill
# counts as paid when Amount Paid + Discount = Amount Due; spend totals keep adding up Amount Paid. Blank = 0
class AddAmountDiscountToRecords < ActiveRecord::Migration[8.1]
  def change
    add_column :records, :amount_discount, :decimal, precision: 12, scale: 2
  end
end
