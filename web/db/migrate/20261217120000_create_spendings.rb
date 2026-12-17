# Spending (the tab): everyday spending one person logs for themselves (lunch, a haircut), already paid,
# no bill. Private: only the person who added a row sees it. Their own kinds (餐飲, 交通…) group it
class CreateSpendings < ActiveRecord::Migration[8.1]
  def change
    create_table :spending_kinds do |t|
      t.references :household, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :name_zh, null: false
      t.string :name_en
      t.string :color
      t.integer :position, null: false, default: 0
      t.datetime :archived_at
      t.timestamps
      t.index %i[user_id household_id name_zh], unique: true
      t.check_constraint "color IS NULL OR color IN ('blue', 'navy', 'purple', 'berry', 'pink', 'orange', 'brown', 'green', 'moss', 'teal')", name: "spending_kinds_color"
    end

    create_table :spendings do |t|
      t.references :household, null: false, foreign_key: true, index: false
      t.references :user, null: false, foreign_key: true, index: false
      t.references :spending_kind, null: false, foreign_key: true
      t.references :payment_method, foreign_key: { on_delete: :nullify }
      t.date :spent_on, null: false
      t.decimal :amount, precision: 12, scale: 2, null: false
      t.string :currency, null: false, default: "TWD"
      t.string :note
      t.timestamps
      t.index %i[user_id household_id spent_on]
      t.index :household_id
      t.check_constraint "amount > 0 AND amount < 1000000", name: "spendings_amount_positive"
    end
  end
end
