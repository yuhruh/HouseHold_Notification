require "test_helper"

class Autopay::SettleTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @home = households(:home)
    Categories::Seed.call(@home)
    @card = @home.payment_methods.create!(user: users(:alex), name: "台新 @GoGo", kind: "card")
  end

  def category(name) = @home.categories.find_by!(name_zh: name)

  test "a kind with no company paid notice is marked paid on its due date, from the auto-pay card" do
    phone = category("網路/電信")
    phone.update!(autopay: true, autopay_payment_method: @card)
    bill = @home.records.create!(record_type: "expense", category: phone, period: Period.parse(2026, "12月"), amount_required: 799, due_on: Date.new(2026, 12, 24))
    later = @home.records.create!(record_type: "expense", category: phone, period: Period.parse(2027, "1月"), amount_required: 799, due_on: Date.new(2027, 1, 24))

    assert_enqueued_with(job: NotifyBillsPaidJob) { Autopay::Settle.call(@home, today: Date.new(2026, 12, 24)) }
    bill.reload
    assert bill.settled
    assert_equal Date.new(2026, 12, 24), bill.paid_on
    assert_equal 799, bill.amount_paid
    assert_equal @card, bill.payment_method
    assert RecordEvent.exists?(record_id: bill.id, action: "autopay_paid")
    assert_not later.reload.settled, "not due yet"
  end

  test "a kind whose company sends a paid notice waits for it" do
    gas = category("瓦斯費")
    gas.update!(autopay: true)
    GasAccount.create!(household: @home, category: gas, customer_code: "1234567890")
    bill = @home.records.create!(record_type: "expense", category: gas, period: Period.parse(2026, "11月-12月"), amount_required: 416, due_on: Date.new(2026, 12, 21))
    assert_empty Autopay::Settle.call(@home, today: Date.new(2026, 12, 24))
    assert_not bill.reload.settled
  end
end
