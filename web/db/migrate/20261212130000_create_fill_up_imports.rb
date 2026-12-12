# Old fill-ups brought in from another app's backup (Scooter Helper). One row is the preview while the
# user checks it (vehicles and fill-ups as read, plus their choices) and, once imported, what Undo takes
# back: the fill-ups and vehicles it made, and the values it changed (`before`)
class CreateFillUpImports < ActiveRecord::Migration[8.1]
  def change
    create_table :fill_up_imports, id: :uuid do |t|
      t.references :household, null: false, foreign_key: true
      t.references :user, foreign_key: { on_delete: :nullify }
      t.string :source, null: false, default: "scooter_helper"
      t.string :filename, null: false
      t.string :sha256, null: false
      t.jsonb :old_vehicles, null: false, default: []
      t.jsonb :rows, null: false, default: []
      t.integer :service_count, null: false, default: 0
      t.jsonb :choices, null: false, default: {}
      t.jsonb :before, null: false, default: {}
      t.integer :imported_count, null: false, default: 0
      t.integer :skipped_count, null: false, default: 0
      t.datetime :expires_at, null: false
      t.datetime :imported_at
      t.datetime :undone_at
      t.timestamps
    end
    add_reference :fill_ups, :fill_up_import, type: :uuid, foreign_key: { on_delete: :nullify }
    add_reference :vehicles, :fill_up_import, type: :uuid, foreign_key: { on_delete: :nullify }
  end
end
