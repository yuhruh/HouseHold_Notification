# The "may not have arrived" notice is worded when it's shown (PRD §6): a reminder keeps why it failed as a
# code (worded in the reader's language) and how it was settled, and the owner's notice keeps which
# reminders it's about. Existing rows get their code from today's English text; existing notices are
# linked to the reminders their summary covered (same household, told at the notice's time).
class AddReasonToReminderDeliveries < ActiveRecord::Migration[8.1]
  def up
    add_column :reminder_deliveries, :reason, :string
    add_column :reminder_deliveries, :resolution, :string
    add_column :notifications, :reminder_delivery_ids, :bigint, array: true, default: [], null: false

    execute <<~SQL
      UPDATE reminder_deliveries SET reason = CASE
        WHEN error = 'no confirmation in 24h' OR EXISTS (SELECT 1 FROM delivery_attempts a WHERE a.reminder_delivery_id = reminder_deliveries.id AND a.error LIKE '%: no confirmation in 24h') THEN 'no_receipt'
        WHEN error = 'no device has notifications enabled' THEN 'no_device'
        WHEN error LIKE 'tried to turn them on in %' THEN 'refused'
        WHEN channel = 'web_push' THEN 'rejected'
        ELSE 'error' END
      WHERE failed_at IS NOT NULL OR status IN ('failed', 'resolved');
      UPDATE notifications n SET reminder_delivery_ids = ARRAY(
        SELECT d.id FROM reminder_deliveries d WHERE d.household_id = n.household_id
          AND d.owner_notified_at BETWEEN n.created_at - interval '1 minute' AND n.created_at ORDER BY d.id)
      WHERE n.kind = 'delivery_failed';
    SQL
  end

  def down
    remove_column :notifications, :reminder_delivery_ids
    remove_column :reminder_deliveries, :resolution
    remove_column :reminder_deliveries, :reason
  end
end
