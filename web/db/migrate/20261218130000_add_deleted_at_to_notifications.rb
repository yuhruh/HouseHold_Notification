# Inbox: a read message deleted from the Read card keeps deleted_at for a day, so Undo can bring it back;
# NotificationCleanupJob removes it after that
class AddDeletedAtToNotifications < ActiveRecord::Migration[8.1]
  def change
    add_column :notifications, :deleted_at, :datetime
    add_index :notifications, :deleted_at, where: "deleted_at IS NOT NULL"
  end
end
