# My spending › Import from another app (a CWMoney 記帳城市 backup first): the preview kept for an hour,
# then the import Undo takes back. Each imported spending keeps the import and the other app's own
# record key, so a newer backup of the same app skips what already came in
class CreateSpendingImports < ActiveRecord::Migration[8.1]
  def change
    create_table :spending_imports, id: :uuid do |t|
      t.references :household, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :source, null: false, default: "cwmoney"
      t.string :filename, null: false
      t.string :sha256, null: false
      t.jsonb :kinds, null: false, default: []
      t.jsonb :accounts, null: false, default: []
      t.jsonb :rows, null: false, default: []
      t.jsonb :skipped, null: false, default: {}
      t.jsonb :choices, null: false, default: {}
      t.jsonb :made, null: false, default: {}
      t.integer :imported_count, null: false, default: 0
      t.datetime :expires_at, null: false
      t.datetime :imported_at
      t.datetime :undone_at
      t.timestamps
    end
    add_index :spending_imports, %i[household_id user_id sha256]

    add_reference :spendings, :spending_import, type: :uuid, foreign_key: true, index: true
    add_column :spendings, :source_key, :string
    add_index :spendings, %i[user_id household_id source_key], where: "source_key IS NOT NULL", name: "index_spendings_on_source_key"
  end
end
