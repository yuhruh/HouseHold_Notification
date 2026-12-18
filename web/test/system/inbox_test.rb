require "test_helper"

# The inbox on a phone: Unread and Read folded at first; ✓ moves one to Read; 🗑 deletes a read one and
# Undo brings it back; Delete all read asks first
class InboxTest < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["INBOX_SHOTS"]

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  setup do
    page.current_window.resize_to(390, 844)
    @home = households(:home)
    @alex = users(:alex)
    @alex.update!(locale: "en")
    note = ->(title, body, ago, read = false) do
      Notification.create!(household: @home, user: @alex, kind: "reminder_digest", title:, body:, url: "/h/#{@home.id}/pending",
                           created_at: ago.ago, read_at: (ago.ago if read))
    end
    note.("Bills due soon (1)", "Gas NT$416 · due Dec 12", 8.days, true)
    note.("Drive backup done", "Bills and 4 new photos saved.", 11.days, true)
    note.("Electricity bill paid", "Power NT$1,105 was marked paid by you.", 16.days, true)
    note.("Water bill paid", "Water NT$412 was marked paid by Sam.", 2.days)
    note.("Toilet paper is running low", "About 4 days left. Time to restock.", 1.day)
    note.("Bills due soon (2)", "Power NT$1,280 · due Dec 21\nInternet NT$699 · due Dec 22", 1.hour)

    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  test "folded at first; ✓, delete with Undo, Delete all read" do
    visit notifications_path
    assert_selector "details[data-inbox]", count: 2
    assert_no_selector "details[data-inbox][open]"
    assert_selector "[data-inbox=unread] summary", text: "Newest: Bills due soon (2)"
    assert_selector "[data-inbox=read] summary", text: "Open to see or delete them."
    shot "1-folded"

    find("[data-inbox=unread] summary").click
    assert_selector "[data-inbox=unread] li", count: 3
    shot "2-unread-open"
    find("[data-inbox=unread] li", text: "Water bill paid").find("button[aria-label='Mark “Water bill paid” as read']").click
    assert_selector "[data-inbox=unread][open] li", count: 2
    assert_selector "[data-inbox=unread] [data-inbox-count]", text: "2"
    assert_selector "[data-inbox=read] [data-inbox-count]", text: "4"

    find("[data-inbox=read] summary").click
    assert_selector "[data-inbox=read] li", text: "Water bill paid"
    find("button[aria-label='Delete “Drive backup done”']").click
    assert_selector "[data-inbox-deleted]", text: "Deleted “Drive backup done”"
    assert_no_selector "[data-inbox=read] li", text: "Drive backup done"
    shot "3-deleted"
    within("[data-inbox-deleted]") { click_on "Undo" }
    assert_selector "[data-inbox=read][open] li", text: "Drive backup done"

    accept_confirm("Delete all 4 read messages?") { click_on "Delete all read (4)" }
    assert_selector "[data-inbox-deleted]", text: "Deleted 4 messages"
    assert_selector "[data-inbox=read]", text: "Nothing here yet."
    assert_equal 2, @alex.notifications.kept.unread.count
  end
end
