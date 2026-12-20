# Google Drive Backup: Bills, My spending and Vehicles, each with its own how-often
# (day, week = Sunday, month = the 1st, tap = only Back Up Now, off)
class AddSchedulesToDriveBackups < ActiveRecord::Migration[8.1]
  def change
    change_table :drive_backups, bulk: true do |t|
      t.string :bills_every, null: false, default: "week"
      t.string :spending_every, null: false, default: "week"
      t.string :vehicles_every, null: false, default: "week"
      t.string :spending_file_id
      t.string :vehicles_file_id
      t.integer :spendings_count, null: false, default: 0
      t.integer :fill_ups_count, null: false, default: 0
      t.check_constraint "bills_every IN ('day', 'week', 'month', 'tap', 'off')", name: "drive_backups_bills_every"
      t.check_constraint "spending_every IN ('day', 'week', 'month', 'tap', 'off')", name: "drive_backups_spending_every"
      t.check_constraint "vehicles_every IN ('day', 'week', 'month', 'tap', 'off')", name: "drive_backups_vehicles_every"
    end
  end
end
