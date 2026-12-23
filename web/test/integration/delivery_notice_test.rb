require "test_helper"

# The owner's "may not have arrived" notice (PRD §6): worded live from its reminders, with steps and Resend
class DeliveryNoticeTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @home = households(:home)
    Categories::Seed.call(@home)
    @sam = users(:google_only)
    @alex = users(:alex)
    water = @home.categories.find_by!(name_zh: "水費")
    @record = @home.records.create!(record_type: "expense", category: water, period: Period.parse(2026, "11月-12月"),
      amount_required: 580, due_on: Date.new(2026, 12, 21))
    @sam.push_subscriptions.create!(endpoint: "https://fcm.googleapis.com/fcm/send/1", p256dh: "a", auth: "b", device_label: "Android · Chrome")
    @calls = []
  end

  def taipei(*args) = Time.find_zone!("Asia/Taipei").local(*args)

  def with_push
    calls = @calls
    original = WebPush.method(:payload_send)
    WebPush.define_singleton_method(:payload_send) { |**args| calls << args; Struct.new(:code).new("201") }
    yield
  ensure
    WebPush.define_singleton_method(:payload_send, original)
  end

  # Sam's 21 Dec push goes out at 09:05 and is never confirmed; the email copy goes; the owner is told the next morning
  def unconfirmed_push(email_copy: true)
    day = Date.new(2026, 12, 21)
    push = ReminderDelivery.create!(household: @home, user: @sam, channel: "web_push", run_on: day)
    ReminderLog.create!(record: @record, user: @sam, kind: "due_today", channel: "web_push", scheduled_on: day, reminder_delivery: push)
    if email_copy
      ReminderDelivery.create!(household: @home, user: @sam, channel: "email", run_on: day, status: "sent",
        dispatched_at: taipei(2026, 12, 21, 9, 5), sent_at: taipei(2026, 12, 21, 9, 5))
    end
    travel_to(taipei(2026, 12, 21, 9, 5)) { with_push { DeliverReminderJob.perform_now(push.id) } }
    travel_to(taipei(2026, 12, 22, 9, 35)) { ConfirmPushReceiptsJob.perform_now }
    travel_to(taipei(2026, 12, 23, 9, 5)) { OwnerFailureSummaryJob.perform_now }
    push.reload
  end

  def notice = @alex.notifications.sole
  def story = css_select("[data-delivery-story]").sole

  test "the summary keeps its reminders and the reason as a code; its saved words are plain" do
    push = unconfirmed_push
    assert_equal [ "failed", "no_receipt" ], [ push.status, push.reason ]
    assert_equal [ push.id ], notice.reminder_delivery_ids
    assert_equal "我的家：1 則手機提醒可能沒送達", notice.title
    assert_equal "Sam · Android · Chrome · 12月21日 帳單提醒：手機一天內沒有回報收到。 Email 版已寄出。", notice.body
  end

  test "in English: Not confirmed, the steps, and Resend to phone" do
    @alex.update!(locale: "en")
    push = unconfirmed_push
    sign_in_as @alex
    travel_to(taipei(2026, 12, 23, 10)) { get notifications_path(open: "unread") }
    assert_select "a", "我的家: 1 phone reminder may not have arrived"
    assert_select story, "[data-story-label='amber']", "Not confirmed"
    assert_includes story.text, "Sam · Android · Chrome · 21 Dec bills reminder"
    steps = css_select("[data-step]").map { it.text.squish }
    assert_equal [ "Sent 21 Dec 09:05", "Phone didn't confirm it by 22 Dec 09:05", "Email copy sent 21 Dec 09:05" ], steps
    form = css_select("[data-delivery-story] form").sole
    assert_equal [ resend_household_reminder_delivery_path(@home, push, from: "inbox"), "Resend to phone" ], [ form["action"], form.at_css("button").text ]
    assert_not_includes response.body, "no confirmation in 24h"
  end

  test "Resend from the inbox comes back to it; the notice turns grey, then green once the phone confirms" do
    push = unconfirmed_push
    sign_in_as @alex
    travel_to(taipei(2026, 12, 23, 11, 8)) do
      assert_enqueued_with(job: DeliverReminderJob, args: [ push.id, { resend: true } ]) do
        post resend_household_reminder_delivery_path(@home, push, from: "inbox")
      end
      assert_redirected_to notifications_path(open: "unread")
      follow_redirect!
      assert_select "#notice", "正在重新傳送。"
      with_push { perform_enqueued_jobs(only: DeliverReminderJob) }
    end
    assert_equal "awaiting_receipt", push.reload.status
    travel_to(taipei(2026, 12, 23, 11, 9)) { get notifications_path(open: "unread") }
    assert_select story, "[data-story-label='grey']", "已重送 · 等手機回報"
    assert_select story, "[data-step='wait']", /已重送\s+12月23日 11:08/
    assert_select story, "form", 0

    travel_to(taipei(2026, 12, 23, 11, 8, 2)) { post JSON.parse(@calls.last[:message])["receipt_url"] }
    assert_equal "sent", push.reload.status
    travel_to(taipei(2026, 12, 23, 11, 10)) { get notifications_path(open: "unread") }
    assert_select story, "[data-story-label='green']", "✓ 重送後已送達"
    assert_equal "手機已收到 12月23日 11:08", css_select("[data-step]").last.text.squish
    assert_select story, "form", 0
  end

  test "no email copy, no step; a member with no phone gets a reason instead of the button; a viewer can't resend" do
    push = unconfirmed_push(email_copy: false)
    @sam.push_subscriptions.destroy_all
    sign_in_as @alex
    get notifications_path(open: "unread")
    assert_select story, "[data-step]", 2
    assert_select story, "form", 0
    assert_includes story.text, "要重送，Sam 需要先在手機上點「開啟通知」。"

    sign_out
    sign_in_as @sam
    assert_no_enqueued_jobs(only: DeliverReminderJob) { post resend_household_reminder_delivery_path(@home, push, from: "inbox") }
    assert_response :forbidden
  end

  test "a notice from before keeps its saved words" do
    Notification.create!(household: @home, user: @alex, kind: "delivery_failed", title: "我的家：1 則提醒未送達",
      body: "Sam（推播：no confirmation in 24h）", url: household_reminder_deliveries_path(@home))
    sign_in_as @alex
    get notifications_path(open: "unread")
    assert_select "[data-delivery-story]", 0
    assert_includes response.body, "Sam（推播：no confirmation in 24h）"
  end

  test "Reminder Delivery says the reason in plain words" do
    unconfirmed_push
    sign_in_as @alex
    get household_reminder_deliveries_path(@home)
    assert_select "p.text-red-700", "手機一天內沒有回報收到。 Email 版已寄出。"
    assert_select "p.text-xs", "· Android · Chrome 一天內沒有回報收到"
  end
end
