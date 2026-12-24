require "test_helper"

# Auto-pay (Ledger settings › Auto-pay): a kind of bill that pays itself. Its bills wait for the company's
# paid notice after the due date instead of going overdue, until they're a week later than usual
class AutopayTest < ActiveSupport::TestCase
  setup do
    @home = households(:home)
    Categories::Seed.call(@home)
    @gas = @home.categories.find_by!(name_zh: "瓦斯費")
  end

  def bill(due_on:, period: Period.parse(2026, "11月-12月"), **attrs)
    @home.records.create!({ record_type: "expense", category: @gas, period:, amount_required: 416, due_on: }.merge(attrs))
  end

  def paid_bill(due, paid)
    bill(due_on: due, paid_on: paid, amount_paid: 416, period: Period.parse(due.year, "#{due.month}月"))
  end

  test "a new bill of an auto-pay kind is auto-pay; maintenance and other kinds aren't" do
    assert_not bill(due_on: Date.new(2026, 12, 21)).autopay?
    @gas.update!(autopay: true)
    assert bill(due_on: Date.new(2027, 2, 21), period: Period.parse(2027, "1月-2月")).autopay?
  end

  test "the usual days to the paid notice come from the last paid bills; 14 with none, at least 3" do
    assert_equal 14, @gas.autopay_lag_days
    paid_bill(Date.new(2026, 6, 20), Date.new(2026, 7, 3))
    paid_bill(Date.new(2026, 8, 20), Date.new(2026, 9, 4))
    paid_bill(Date.new(2026, 10, 20), Date.new(2026, 11, 4))
    assert_equal 15, @home.categories.find(@gas.id).autopay_lag_days, "the middle of 13, 15, 15"

    water = @home.categories.find_by!(name_zh: "水費")
    @home.records.create!(record_type: "expense", category: water, period: Period.parse(2026, "9月-10月"), amount_required: 580,
      due_on: Date.new(2026, 12, 21), paid_on: Date.new(2026, 12, 15), amount_paid: 580)
    assert_equal 3, water.autopay_lag_days, "paid early: 3 at least"
  end

  test "past its due date it's paying itself, not overdue, until a week after the usual day" do
    @gas.update!(autopay: true)
    record = bill(due_on: Date.new(2026, 12, 21)) # usual: 14 days → Jan 4; late after Jan 11
    assert_equal :unpaid, record.status(today: Date.new(2026, 12, 20))
    assert_equal :autopay, record.status(today: Date.new(2026, 12, 22))
    assert_equal Date.new(2027, 1, 4), record.autopay_expected_on
    assert_equal :autopay, record.status(today: Date.new(2027, 1, 11))
    assert_equal :overdue, record.status(today: Date.new(2027, 1, 12))
    assert record.autopay_late?(Date.new(2027, 1, 12))
  end
end
