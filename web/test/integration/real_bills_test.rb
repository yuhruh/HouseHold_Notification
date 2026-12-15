require "test_helper"

# Bills, To Pay, Coming Up and reminders over bills shaped like a real household's (RealBillsHelper):
# imported, added by hand, synced, and next period's typed in ahead with no amount, due date or schedule
class RealBillsTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    @zone = Time.find_zone!(users(:alex).time_zone)
    travel_to @zone.now.change(hour: 8, min: 5)
    @today = @zone.today
    @bills = seed_real_bills(@home, today: @today)
    sign_in_as users(:alex)
  end

  test "only bills with something to pay are To Pay; the ones not in yet wait on Coming Up, whoever made them" do
    to_pay = Records::ToPay.new(@home, today: @today)
    assert_equal [ @bills[:management], @bills[:gas], @bills[:electricity] ].map(&:id).sort, to_pay.bills.map(&:id).sort
    assert_equal @bills[:waiting].map(&:id).sort, to_pay.waiting.map(&:id).sort
    assert @bills[:waiting].none?(&:recurring_template_id), "typed in ahead, not made by a schedule"

    get household_pending_path(@home)
    assert_select "[data-testid=to-pay-summary]", /3 張帳單要繳\s*NT\$5,673/
    @bills[:waiting].each { assert_select "li#record_#{it.id}", 0 }
    assert_select "[data-testid=to-pay-coming-up]", /3 張帳單還沒寄來/

    get household_coming_up_path(@home)
    assert_select "h2#waiting-for-bill", /\(3\)/
    assert_select "li", /等台電 email 寄來/, "the source comes from the last 電費 the email filled in"
    assert_select "li.bg-sky-50", /水費/, "the schedule's next bill"
  end

  test "reminders go out for bills to pay and the task, not for bills that haven't come in" do
    Reminders::Run.call
    reminded = ReminderLog.where(record_id: @home.records.select(:id)).pluck(:record_id)
    assert_includes reminded, @bills[:management].id, "overdue"
    assert_includes reminded, @bills[:task].id, "a task with no due date repeats weekly"
    @bills[:waiting].each { assert_not_includes reminded, it.id, "#{it.title} hasn't come in" }
    (@bills[:imported] + [ @bills[:water_paid] ]).each { assert_not_includes reminded, it.id, "paid" }
  end
end
