require "test_helper"

# The inbox: Unread and Read cards, folded; read by opening, ✓ or Mark all as read; read ones deleted with Undo
class NotificationsTest < ActionDispatch::IntegrationTest
  setup do
    @alex = users(:alex)
    @home = households(:home)
    sign_in_as @alex
  end

  def note(title, read: false, url: nil, user: @alex, at: Time.current)
    Notification.create!(household: @home, user:, kind: "reminder_digest", title:, url:, read_at: (at if read), created_at: at)
  end

  def counts = css_select("[data-inbox] [data-inbox-count]").map { it.text.strip }

  test "opening the inbox marks nothing read; both cards folded, with counts and the newest unread" do
    note "Water bill paid", at: 2.days.ago
    newest = note "Bills due soon (2)", url: household_pending_path(@home), at: 1.hour.ago
    note "Drive backup done", read: true, at: 5.days.ago

    get notifications_path
    assert_response :success
    assert_select "details[data-inbox]", 2
    assert_select "details[data-inbox][open]", 0, "both folded when the page opens"
    assert_equal %w[2 1], counts
    assert_select "[data-inbox=unread] summary", /Bills due soon \(2\)/
    assert_select "[data-inbox=unread] li[data-notification='#{newest.id}'] a[href='#{open_notification_path(newest)}']"
    assert_select "[data-inbox=read] li", 1
    assert_equal 2, @alex.notifications.unread.count
    assert_select "header a[href='#{notifications_path}'] span", "2"
  end

  test "✓ moves one to Read; opening one marks it read and goes where it points, only inside the app" do
    one = note "Water bill paid"
    out = note "Elsewhere", url: "https://example.com/x"
    linked = note "Due soon", url: household_pending_path(@home)

    patch mark_read_notification_path(one)
    assert_redirected_to notifications_path(open: "unread")
    assert one.reload.read_at

    get open_notification_path(linked)
    assert_redirected_to household_pending_path(@home)
    assert linked.reload.read_at

    get open_notification_path(out)
    assert_redirected_to notifications_path
    assert out.reload.read_at

    get notifications_path
    assert_equal %w[0 3], counts
    assert_select "[data-inbox=unread]", /沒有未讀的通知/
  end

  test "Mark all as read" do
    2.times { note "Due" }
    post read_all_notifications_path
    assert_redirected_to notifications_path(open: "read")
    assert_empty @alex.notifications.unread
  end

  test "delete takes a read one away, Undo brings it back; unread ones and other people's can't be deleted" do
    read = note "Drive backup done", read: true
    unread = note "Bills due soon"
    other = note "Theirs", read: true, user: users(:newbie)

    delete notification_path(read)
    assert_redirected_to notifications_path(open: "read")
    assert read.reload.deleted_at
    follow_redirect!
    assert_select "[data-inbox=read] li", 0
    assert_select "[data-inbox-deleted]", /已刪除「Drive backup done」/
    undo = css_select("[data-inbox-deleted] form").first["action"]

    delete notification_path(unread)
    assert_response :not_found
    assert_nil unread.reload.deleted_at
    delete notification_path(other)
    assert_response :not_found

    post undo
    assert_nil read.reload.deleted_at
    get notifications_path
    assert_select "[data-inbox=read] li[data-notification='#{read.id}']"
  end

  test "Delete all read asks first, deletes only read ones, and Undo restores them; the bell skips deleted" do
    3.times { |i| note "Old #{i}", read: true }
    keep = note "Still unread"
    get notifications_path
    assert_select "[data-inbox=read] form[data-turbo-confirm='要刪除全部 3 則已讀通知嗎？']"

    delete clear_read_notifications_path
    assert_equal 3, @alex.notifications.where.not(deleted_at: nil).count
    assert_nil keep.reload.deleted_at
    follow_redirect!
    assert_select "[data-inbox-deleted]", /已刪除 3 則通知/
    assert_equal %w[1 0], counts
    assert_select "header a[href='#{notifications_path}'] span", "1"

    post css_select("[data-inbox-deleted] form").first["action"]
    assert_equal 0, @alex.notifications.where.not(deleted_at: nil).count
  end

  test "an unread one that's deleted elsewhere doesn't count on the bell" do
    note("Gone", at: 1.hour.ago).update!(deleted_at: Time.current)
    get notifications_path
    assert_select "header a[href='#{notifications_path}'] span", 0
  end

  test "the cleanup removes only what was deleted over a day ago" do
    old = note("Old", read: true).tap { it.update!(deleted_at: 25.hours.ago) }
    fresh = note("Fresh", read: true).tap { it.update!(deleted_at: 1.hour.ago) }
    kept = note "Kept", read: true
    NotificationCleanupJob.perform_now
    assert_not Notification.exists?(old.id)
    assert Notification.exists?(fresh.id)
    assert Notification.exists?(kept.id)
  end
end
