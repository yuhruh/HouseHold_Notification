require "test_helper"

# What auto-pay changes by itself: To Pay, Coming Up and reminders
class Autopay::ToPayAndRemindersTest < ActiveSupport::TestCase
  setup do
    @home = households(:home)
    Categories::Seed.call(@home)
    @gas = @home.categories.find_by!(name_zh: "瓦斯費")
    @gas.update!(autopay: true)
    @bill = @home.records.create!(record_type: "expense", category: @gas, period: Period.parse(2026, "11月-12月"),
      amount_required: 416, due_on: Date.new(2026, 12, 21))
  end

  def to_pay(today) = Records::ToPay.new(@home, today:)
  def stage(today, lead: 3) = Reminders::Schedule.current_stage(@home.records.find(@bill.id), today, lead_days: lead)

  test "before its due date it's on Coming Up, not To Pay; after it, the quiet line; late, Overdue" do
    before = to_pay(Date.new(2026, 12, 18))
    assert_empty before.soon
    assert_includes before.later, @bill
    assert_equal 0, before.count
    assert_nil before.next_up, "it never moves to To Pay"

    waiting = to_pay(Date.new(2026, 12, 24))
    assert_empty waiting.overdue
    assert_equal [ @bill ], waiting.autopaying
    assert_equal 0, waiting.count

    late = to_pay(Date.new(2027, 1, 12))
    assert_equal [ @bill ], late.overdue
    assert_empty late.autopaying
    assert_equal 1, late.count
  end

  test "reminders: one note that it pays itself, nothing while it waits, then not confirmed and overdue" do
    assert_nil stage(Date.new(2026, 12, 17))
    assert_equal [ "autopay_soon", Date.new(2026, 12, 18) ], stage(Date.new(2026, 12, 18))
    assert_equal [ "autopay_soon", Date.new(2026, 12, 18) ], stage(Date.new(2026, 12, 21)), "same claim on the due date"
    assert_nil stage(Date.new(2026, 12, 24)), "no overdue reminders while waiting"
    assert_nil stage(Date.new(2027, 1, 11))
    assert_equal [ "autopay_late", Date.new(2027, 1, 12) ], stage(Date.new(2027, 1, 12))
    assert_equal [ "overdue", Date.new(2027, 1, 15) ], stage(Date.new(2027, 1, 16))
    assert_nil stage(Date.new(2026, 12, 18), lead: 0), "no lead days: no note"
  end

  test "the reminder text" do
    I18n.with_locale(:en) do
      record = @home.records.find(@bill.id)
      assert_match "pays itself on Dec 21 (auto-pay)", Reminders::Wording.line(record, "autopay_soon", Date.new(2026, 12, 18))
      assert_match "auto-pay not confirmed yet (due Dec 21)", Reminders::Wording.line(record, "autopay_late", Date.new(2027, 1, 12))
    end
  end

  test "the overdue filter in Bills › All leaves out bills waiting for the paid notice" do
    filter = ->(today) { Records::Filter.new(@home, ActionController::Parameters.new(status: "overdue").permit!, today:).records }
    assert_not_includes filter.(Date.new(2026, 12, 24)), @bill
    assert_includes filter.(Date.new(2027, 1, 12)), @bill
  end
end
