# Daily: inbox messages deleted from the Read card over a day ago go for good (until then Undo brings
# them back). Their delivery attempts go with them (foreign key on delete cascade)
class NotificationCleanupJob < ApplicationJob
  queue_as :default

  def perform
    Notification.where(deleted_at: ...1.day.ago).delete_all
  end
end
