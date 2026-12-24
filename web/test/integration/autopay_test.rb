require "test_helper"

# Ledger settings › Auto-pay, and what it changes on To Pay, Coming Up and Record Payment
class AutopayIntegrationTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    Categories::Seed.call(@home)
    @gas = @home.categories.find_by!(name_zh: "瓦斯費")
    @card = @home.payment_methods.create!(user: users(:alex), name: "Pi 錢包", kind: "e_wallet")
    GasAccount.create!(household: @home, category: @gas, customer_code: "1234567890", payment_method: @card)
    @bill = @home.records.create!(record_type: "expense", category: @gas, period: Period.parse(2026, "11月-12月"),
      amount_required: 416, due_on: Date.new(2026, 12, 21))
    @old = @home.records.create!(record_type: "expense", category: @gas, period: Period.parse(2026, "9月-10月"),
      amount_required: 377, due_on: Date.new(2026, 10, 20), paid_on: Date.new(2026, 11, 4), amount_paid: 377)
  end

  # Pages in English (the user's language)
  def sign_in_en(user) = sign_in_as(user.tap { it.update!(locale: "en") })

  def taipei(*args) = Time.find_zone!("Asia/Taipei").local(*args)

  test "the Auto-pay section lists the regular bills; turning one on covers its unpaid bills, not paid ones" do
    sign_in_en users(:alex)
    get household_autopays_path(@home)
    assert_response :success
    assert_select "nav a[aria-current=page]", text: /Auto-pay/
    assert_select "[data-testid=autopay-regular] [data-category=瓦斯費]", text: /Comes in from Gas/

    patch household_autopay_path(@home, @gas), params: { category: { autopay: "1", payment_method_id: "" } }
    assert_redirected_to household_autopays_path(@home, anchor: "autopay-#{@gas.id}")
    @gas.reload
    assert @gas.autopay?
    assert_equal @card, @gas.autopay_payment_method, "the gas account's card"
    assert @bill.reload.autopay?
    assert_not @old.reload.autopay?, "a paid bill keeps what it was"

    follow_redirect!
    assert_select "[data-category=瓦斯費] [data-testid=autopay-ends]", text: /Waits for the company's paid notice, usually 15 days/

    patch household_autopay_path(@home, @gas), params: { category: { autopay: "0", payment_method_id: @card.id } }
    assert_not @gas.reload.autopay?
    assert_not @bill.reload.autopay?
  end

  test "a viewer sees it but can't change it" do
    sign_in_as users(:google_only)
    get household_autopays_path(@home)
    assert_response :success
    assert_select "input[role=switch][disabled]"
    patch household_autopay_path(@home, @gas), params: { category: { autopay: "1" } }
    assert_not @gas.reload.autopay?
  end

  test "To Pay: a bill paying itself is one quiet line with It's Paid, not a bill to pay" do
    @gas.update!(autopay: true, autopay_payment_method: @card)
    @bill.update!(autopay: true)
    sign_in_en users(:alex)
    travel_to taipei(2026, 12, 24, 10) do
      get household_pending_path(@home)
      assert_select "[data-testid=to-pay-summary]", text: /Nothing to pay right now\s*1 paying automatically/
      assert_select "[data-testid=to-pay-autopay]", text: /1 bill paying automatically/
      assert_select "[data-testid=to-pay-autopay]", text: /Waiting for the paid notice · usually by Jan 5/
      assert_select "[data-testid=to-pay-autopay] a[href=?]", edit_household_record_path(@home, @bill, pay: 1), text: /It's Paid/
      assert_select "li##{ActionView::RecordIdentifier.dom_id(@bill)}", count: 0

      get edit_household_record_path(@home, @bill, pay: 1)
      assert_select "input[name='record[paid_on]'][value=?]", "2026-12-21"
      assert_select "select[name='record[payment_method_id]'] option[selected][value=?]", @card.id.to_s
    end

    travel_to taipei(2027, 1, 13, 10) do
      get household_pending_path(@home)
      assert_select "li##{ActionView::RecordIdentifier.dom_id(@bill)}", text: /Auto-pay not confirmed · 23 days since Dec 21/
      assert_select "[data-testid=to-pay-autopay]", count: 0
    end
  end

  test "Coming Up: an auto-pay bill pays itself and never moves to To Pay" do
    @gas.update!(autopay: true)
    @bill.update!(autopay: true)
    sign_in_en users(:alex)
    travel_to taipei(2026, 12, 18, 10) do
      get household_coming_up_path(@home)
      assert_select "li##{ActionView::RecordIdentifier.dom_id(@bill)}", text: /Pays itself Dec 21/
      assert_select "li##{ActionView::RecordIdentifier.dom_id(@bill)}", text: /Moves to To Pay/, count: 0
    end
  end

  test "Edit Details: one bill can be paid by hand this time" do
    @gas.update!(autopay: true)
    @bill.update!(autopay: true)
    sign_in_en users(:alex)
    get edit_household_record_path(@home, @bill)
    assert_select "input[type=checkbox][name='record[autopay]'][checked]"
    patch household_record_path(@home, @bill), params: { record: { autopay: "0", lock_version: @bill.lock_version } }
    assert_not @bill.reload.autopay?
  end
end
