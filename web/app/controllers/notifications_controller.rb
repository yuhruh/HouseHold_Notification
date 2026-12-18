# The in-app inbox, across the user's ledgers: an Unread card and a Read card, both folded when the page
# opens (?open=unread|read keeps one open after an action). Opening the inbox marks nothing read: a
# message is read once it's opened (its link), ticked ✓, or Mark all as read. Read ones can be deleted,
# one or all; Undo (restore, ?at= the delete's time) brings them back for a day (NotificationCleanupJob)
class NotificationsController < ApplicationController
  READ_SHOWN = 100

  before_action :set_notification, only: %i[mark_read open destroy]

  def index
    mine = Current.user.notifications.kept.includes(:household)
    @unread = mine.unread.order(created_at: :desc).to_a
    @read = mine.seen.order(created_at: :desc).limit(READ_SHOWN).to_a
    @read_count = mine.seen.count
    @open = params[:open].presence_in(%w[unread read])
  end

  def mark_read
    read!(@notification)
    redirect_to notifications_path(open: "unread"), status: :see_other
  end

  # The title's link: marks it read, then goes where it points (a path in this app only)
  def open
    read!(@notification)
    url = @notification.url.to_s
    redirect_to(url.start_with?("/") && !url.start_with?("//") ? url : notifications_path, status: :see_other)
  end

  def read_all
    Current.user.notifications.kept.unread.update_all(read_at: Time.current)
    redirect_to notifications_path(open: "read"), status: :see_other
  end

  # Only a read one: unread messages can't be deleted
  def destroy
    raise ActiveRecord::RecordNotFound if @notification.read_at.nil?
    at = Time.current
    @notification.update!(deleted_at: at)
    deleted(at, t(".deleted", title: @notification.title))
  end

  def clear_read
    at = Time.current
    count = Current.user.notifications.kept.seen.update_all(deleted_at: at)
    deleted(at, t(".deleted", count:))
  end

  def restore
    at = Time.iso8601(params[:at].to_s) rescue nil
    Current.user.notifications.where(deleted_at: at).update_all(deleted_at: nil) if at
    redirect_to notifications_path(open: "read"), status: :see_other
  end

  private
    def set_notification
      @notification = Current.user.notifications.kept.find(params[:id])
    end

    def read!(notification)
      notification.update!(read_at: Time.current) if notification.read_at.nil?
    end

    # The bottom message with Undo (supply-toast hides it after 8 seconds)
    def deleted(at, message)
      flash[:inbox_deleted] = { "message" => message, "at" => at.iso8601(6) }
      redirect_to notifications_path(open: "read"), status: :see_other
    end
end
