require "test_helper"

class RemindersTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    Categories::Seed.call(@home)
    @water = @home.categories.find_by!(name_zh: "水費")
    sign_in_as users(:alex)
  end

  # The app's "today" is the signed-in user's local date (Asia/Taipei), not the server's UTC one;
  # between 00:00 and 08:00 Taipei they differ
  def today = Time.find_zone!(users(:alex).time_zone).today

  # A date as Bills shows it in 中文: 12月25日, with the year when it isn't this year
  def day(date) = "#{"#{date.year}年" unless date.year == today.year}#{date.month}月#{date.day}日"

  def bill(**attrs)
    @home.records.create!({ record_type: "expense", category: @water, period: Period.parse(2026, "9月-10月"), amount_required: 580 }.merge(attrs))
  end

  test "To Pay groups overdue, due soon, maintenance and no-due-date bills; bills due later are on Coming Up" do
    bill(due_on: today - 2)
    bill(due_on: today + 5, details: "B")
    bill(details: "C")
    later = bill(due_on: today + 36, details: "D")
    get household_pending_path(@home)
    assert_response :success
    assert_select "h2", /逾期 \(1\)/
    assert_select "h2", /30 天內到期 \(1\)/
    assert_select "h2", /未設定到期日 \(1\)/
    assert_select "li#record_#{later.id}", 0
    assert_select "a[href=?]", household_coming_up_path(@home), /下一筆：水費 會在 #{day(today + 6)} 移到待繳區/
    assert_select "main nav a[aria-current=page]", /待繳\s*3/, "bills due later aren't counted"

    get household_coming_up_path(@home)
    assert_response :success
    assert_select "main nav a[aria-current=page][href=?]", household_coming_up_path(@home), /即將到來\s*1/
    assert_select "li#record_#{later.id} p.text-amber-900", /36 天後到期/
    assert_select "li#record_#{later.id} p", /#{day(today + 6)} 移到待繳/
  end

  test "To Pay sums up the bills; bills waiting for their bill are on Coming Up, not counted as to pay" do
    soon = bill(due_on: today + 6, amount_required: 416)
    bill(due_on: today + 13, amount_required: 3257)
    own = bill(amount_required: 500, details: "自己記的")
    unlinked = bill(amount_required: nil, period: Period.parse(2026, "11月-12月"), details: "沒有排程")
    electricity = @home.categories.find_by!(name_zh: "電費")
    template = @home.recurring_templates.create!(category: electricity, interval_months: 2, starts_on: Date.new(2026, 9, 1))
    @home.records.create!(record_type: "expense", category: electricity, period: Period.parse(2026, "9月-10月"), recurring_template: template,
      amount_required: 3257, due_on: today + 40, external_ref: "taipower:TEST-1")
    waiting = @home.records.create!(record_type: "expense", category: electricity, period: Period.parse(2026, "11月-12月"), recurring_template: template)

    get household_pending_path(@home)
    assert_select "[data-testid=to-pay-summary]", /3 張帳單要繳\s*NT\$4,173 · 最早一張 #{day(soon.due_on)} 到期/
    assert_select "h2", /未設定到期日 \(1\)/, "a bill added by hand with an amount and no due date is still to pay"
    assert_select "li#record_#{own.id}"
    assert_select "li#record_#{waiting.id}", 0
    assert_select "li#record_#{unlinked.id}", 0, "no amount and no due date waits too, schedule or not"
    assert_select "main nav a[aria-current=page]", /待繳\s*3/
    assert_select "[data-testid=to-pay-coming-up]", /2 張帳單還沒寄來 · 水費和電費 \(2026 11月-12月\)/

    get household_coming_up_path(@home)
    assert_select "h2#waiting-for-bill", /等待帳單 \(2\)/
    assert_select "li#record_#{unlinked.id}", /水費.*沒有排程.*還沒寄來，收到後打開填入金額。/m
    assert_select "li#record_#{waiting.id}", /電費.*2026 11月-12月.*等台電 email 寄來/m
    assert_select "main nav a[aria-current=page]", /即將到來\s*#{Records::ToPay.new(@home, today:).coming_up_count}/

    get household_path(@home)
    assert_select "span", /另有 1 筆未繳/, "only the bill added by hand, not the waiting one"
  end

  test "To Pay with nothing left says so in green" do
    bill(paid_on: today, amount_paid: 580)
    get household_pending_path(@home)
    assert_select "[data-testid=to-pay-summary].bg-green-50", "目前沒有要繳的帳單"
  end

  test "pending cards say what each bill needs, link to it, and have no Mark Paid button" do
    overdue = bill(due_on: today - 2)
    get household_pending_path(@home)
    assert_select "li#record_#{overdue.id}" do
      assert_select "p.text-red-700", "已逾期 2 天 · 還要繳 NT$580"
      assert_select "a[href=?]", household_record_path(@home, overdue)
      assert_select "details[data-controller=dropdown] summary", /稍後提醒/, "the menu closes on a click outside it, like the header menus"
    end
    assert_select "form[action*=mark_paid], a[href*=mark_paid]", 0
  end

  test "pending maintenance cards say Not done yet with the expected cost, not what's left to pay" do
    ac = @home.categories.find_by!(record_type: "maintenance", name_zh: "冷氣清洗")
    record = @home.records.create!(record_type: "maintenance", category: ac, period: Period.parse(2026, "11月"), amount_required: 925)
    get household_pending_path(@home)
    assert_select "li#record_#{record.id} p.text-amber-900", "尚未完成 · 預計花費 NT$925"
  end

  test "the old /upcoming address redirects to /pending" do
    get "/h/#{@home.id}/upcoming"
    assert_redirected_to household_pending_path(@home)
  end

  test "snooze is personal and can be cancelled; past or far dates are refused" do
    record = bill(due_on: today)
    post snooze_household_record_path(@home, record, days: 7)
    assert_equal today + 7, ReminderSnooze.find_by!(record:, user: users(:alex)).until_on
    post snooze_household_record_path(@home, record, until_on: (today + 90).iso8601)
    assert_equal today + 7, ReminderSnooze.find_by!(record:).until_on
    delete snooze_household_record_path(@home, record)
    assert_empty ReminderSnooze.where(record:)

    sign_out
    sign_in_as users(:google_only)
    post snooze_household_record_path(@home, record, days: 3)
    assert ReminderSnooze.exists?(record:, user: users(:google_only)), "viewers can snooze"
  end

  test "restart reminders after the cap is logged" do
    record = bill(due_on: today - 40)
    get household_record_path(@home, record)
    assert_select "span", "提醒已停止"
    post restart_reminders_household_record_path(@home, record)
    assert_equal today, record.reload.reminders_restarted_on
    assert RecordEvent.exists?(record_id: record.id, action: "reminders_restarted")
  end

  test "maintenance Done opens a prefilled record in the same chain and clears the old next-due date" do
    ac = @home.categories.find_by!(name_zh: "冷氣清洗")
    old = @home.records.create!(record_type: "maintenance", category: ac, details: "客廳", period: Period.parse(2026, "4月"),
      paid_on: Date.new(2026, 4, 1), next_due_on: today)
    get done_household_record_path(@home, old)
    assert_select "input[name='record[details]'][value='客廳']"
    assert_select "input[name=continues_id][value='#{old.id}']"
    post household_records_path(@home), params: { continues_id: old.id, record: { category_id: ac.id, details: "客廳",
      period_year: today.year, period_start_month: today.month, period_end_month: today.month,
      paid_on: today.iso8601, next_due_on: (today + 180).iso8601, currency: "TWD", reminder_frequency: "none" } }
    assert_nil old.reload.next_due_on
    assert_equal today + 180, @home.records.order(:id).last.next_due_on
  end

  test "a recurring bill that isn't created yet is on Coming Up, named on To Pay's Next up and above All" do
    ac = @home.categories.find_by!(name_zh: "冷氣清洗")
    start = today.next_month.beginning_of_month >> 1
    @home.recurring_templates.create!(category: ac, details: "客廳", interval_months: 2, starts_on: start, lead_days: 7)
    moves = day(start - 7)

    get household_coming_up_path(@home)
    assert_select "h2", /#{start.year} #{start.month}月/
    assert_select "li.bg-sky-50 p.text-sky-900", /尚未完成/, "reads like a not-done task, in sky"
    assert_select "li.bg-sky-50", /冷氣清洗.*客廳.*#{moves} 移到待繳.*每 2 個月/m
    assert_select "a[href=?]", household_recurring_templates_path(@home)

    get household_pending_path(@home)
    assert_select "a[href=?]", household_coming_up_path(@home), /下一筆：冷氣清洗 會在 #{moves} 移到待繳區/
    get household_records_path(@home)
    assert_select "a[href=?]", household_coming_up_path(@home), /1 筆定期帳單已排定，尚未建立：冷氣清洗/
    get household_path(@home)
    assert_select "span", /1 筆即將到來/
  end

  test "a bill still waiting to come in says its repeat reminder starts once the amount is in" do
    waiting = bill(amount_required: nil, reminder_frequency: "weekly", reminder_starts_on: today)
    get household_record_path(@home, waiting)
    assert_select "dd", "每週，填上金額後開始"

    waiting.update!(amount_required: 580)
    get household_record_path(@home, waiting)
    assert_select "dd", "每週"
  end

  test "a recurring maintenance record drops its next-due date, so Done can't make an unlinked duplicate" do
    ac = @home.categories.find_by!(name_zh: "冷氣清洗")
    old = @home.records.create!(record_type: "maintenance", category: ac, details: "客廳", period: Period.parse(2026, "4月"),
      paid_on: Date.new(2026, 4, 1), next_due_on: today)
    template = @home.recurring_templates.create!(category: ac, details: "客廳", interval_months: 2, starts_on: Date.new(2026, 4, 1))
    old.update!(recurring_template: template)
    assert_nil old.next_due_on
    get done_household_record_path(@home, old.tap { it.update_column(:next_due_on, today) })
    assert_redirected_to household_record_path(@home, old)
    get edit_household_record_path(@home, old)
    assert_select "input[name='record[next_due_on]']", count: 0
  end

  test "inbox lists notifications, unread until opened; preferences save per household" do
    Notification.create!(household: @home, user: users(:alex), kind: "reminder_digest", title: "我的家：1 筆帳單需要處理", body: "水費")
    get household_records_path(@home)
    assert_select "header a[href='#{notifications_path}'] span", "1"
    get notifications_path
    assert_select "li", /水費/
    assert_select "header nav > a[href='#{household_pending_path(@home)}']", 1, "Bills keeps linking to the household outside it"
    assert_select "nav[aria-label='主要頁面'] a[href='#{household_pending_path(@home)}']", 1, "so does the tab bar"
    assert_equal 1, users(:alex).notifications.unread.count, "opening the inbox no longer marks them read"

    patch account_notification_preference_path(@home.id), params: { notification_preference: { email: "0", web_push: "1" } }
    assert_redirected_to account_section_path(:notifications)
    assert_not NotificationPreference.find_by!(user: users(:alex), household: @home).email
    get account_section_path(:notifications)
    assert_response :success
  end

  test "deleting a bill takes it out of the inbox: its own digest goes, a shared digest is rewritten without it" do
    zone = Time.find_zone!("Asia/Taipei")
    water = bill(due_on: Date.new(2026, 10, 20))
    gas = bill(due_on: Date.new(2026, 10, 20), details: "B 棟")
    travel_to(zone.local(2026, 10, 20, 8, 5)) { Reminders::Run.call }
    note = users(:alex).notifications.sole
    assert_match "2 筆", note.title
    note.update!(read_at: Time.current)

    delete household_record_path(@home, gas)
    note.reload
    assert_match "1 筆", note.title
    assert_no_match "B 棟", note.body
    assert_equal household_record_path(@home, water), note.url
    assert note.read_at, "stays read"

    delete household_record_path(@home, water)
    assert_empty users(:alex).notifications
  end
end
