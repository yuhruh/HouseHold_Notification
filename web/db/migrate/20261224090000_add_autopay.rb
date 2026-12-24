# Auto-pay (Ledger settings › Auto-pay): a kind of bill (category) that pays itself, with the card it's
# paid from. Each bill keeps its own copy (records.autopay), set when it's made, so turning it off later
# leaves bills already paid as they were
class AddAutopay < ActiveRecord::Migration[8.1]
  def change
    add_column :categories, :autopay, :boolean, default: false, null: false
    add_reference :categories, :autopay_payment_method, foreign_key: { to_table: :payment_methods, on_delete: :nullify }, index: true
    add_column :records, :autopay, :boolean, default: false, null: false

    # A bill with no company paid notice marked paid on its due date (Autopay::Settle)
    actions = "'created', 'updated', 'deleted', 'marked_paid', 'import_created', 'import_updated', 'import_undone', " \
      "'template_updated', 'reminders_restarted', 'gas_synced', 'gas_paid', 'taipower_synced', 'taipower_paid', 'water_synced', 'water_paid'"
    remove_check_constraint :record_events, "action IN (#{actions})", name: "record_events_action"
    add_check_constraint :record_events, "action IN (#{actions}, 'autopay_paid')", name: "record_events_action"
  end
end
