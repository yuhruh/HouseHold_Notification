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

  test "To Pay: a bill paying itself is a raised blue card with It's Paid, not a bill to pay" do
    @gas.update!(autopay: true, autopay_payment_method: @card)
    @bill.update!(autopay: true)
    sign_in_en users(:alex)
    travel_to taipei(2026, 12, 24, 10) do
      get household_pending_path(@home)
      assert_select "[data-testid=to-pay-summary]", text: /Nothing to pay right now\s*1 paying automatically/
      assert_select "[data-testid=to-pay-autopay] h2", text: "↻ Paying Automatically (1)"
      card = "[data-testid=to-pay-autopay] li.card-raised##{ActionView::RecordIdentifier.dom_id(@bill, :autopay)}"
      assert_select card, text: /Pays itself with Pi 錢包 · was due Dec 21 · waiting for 欣桃's notice/
      assert_select card, text: /Usually confirmed by Jan 5/
      assert_select "#{card} a[href=?]", household_record_path(@home, @bill), text: /Details/
      assert_select "#{card} a[href=?]", edit_household_record_path(@home, @bill, pay: 1), text: /It's Paid/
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

  # H1: the card's name and digits are only for the member who added it
  test "To Pay: another member sees whose card it is, never its name" do
    @gas.update!(autopay: true, autopay_payment_method: @card)
    @bill.update!(autopay: true)
    sign_in_en users(:google_only)
    travel_to taipei(2026, 12, 24, 10) do
      get household_pending_path(@home)
      assert_select "[data-testid=to-pay-autopay]", text: /Pays itself with Alex's e-wallet/
      assert_no_match "Pi 錢包", response.body
      assert_select "[data-testid=to-pay-autopay] a", text: /It's Paid/, count: 0 # a viewer can't record payments
    end
  end

  # The paid notice marks it paid: a raised green card for today and tomorrow, until ✕ Got It
  test "To Pay: a bill the notice marked paid is a green card until Got It, and All says Paid · auto" do
    @gas.update!(autopay: true, autopay_payment_method: @card)
    @bill.update!(autopay: true)
    travel_to taipei(2026, 12, 28, 11, 30) do
      @bill.update!(paid_on: Date.new(2026, 12, 28), amount_paid: 416, payment_method: @card)
      RecordEvent.log!(@bill, :gas_paid, user: nil)
    end
    sign_in_en users(:alex)
    card = "[data-testid=to-pay-autopaid] li.card-raised##{ActionView::RecordIdentifier.dom_id(@bill, :autopaid)}"
    travel_to taipei(2026, 12, 28, 18) do
      get household_pending_path(@home)
      assert_select "[data-testid=to-pay-autopaid] h2", text: "✓ Paid Automatically (1)"
      assert_select card, text: /Paid automatically · 欣桃 confirmed it today/
      assert_select card, text: /NT\$416 · Pi 錢包/
      assert_select "[data-testid=to-pay-autopay]", count: 0

      get household_records_path(@home)
      assert_match "↻ Paid · auto", response.body
      get household_records_path(@home, status: "paid_auto")
      assert_select "a[href=?]", household_record_path(@home, @bill)
      assert_select "a[href=?]", household_record_path(@home, @old), count: 0
    end
    travel_to taipei(2026, 12, 29, 9) do
      get household_pending_path(@home)
      assert_select card, text: /confirmed it yesterday/

      patch household_autopaid_path(@home, @bill)
      assert_redirected_to household_pending_path(@home)
      assert_equal [ @bill.id ], users(:alex).reload.autopay_seen
      get household_pending_path(@home)
      assert_select "[data-testid=to-pay-autopaid]", count: 0
    end
    sign_in_en users(:google_only)
    travel_to taipei(2026, 12, 29, 9) do
      get household_pending_path(@home)
      assert_select card, text: /NT\$416 · Alex's e-wallet/, message: "Got It is each member's own"
    end
    travel_to taipei(2026, 12, 30, 9) do
      get household_pending_path(@home)
      assert_select "[data-testid=to-pay-autopaid]", count: 0, message: "gone after tomorrow"
    end
  end

  test "To Pay: a bill someone marked paid by hand gets no green card" do
    @gas.update!(autopay: true)
    @bill.update!(autopay: true, paid_on: Date.new(2026, 12, 23), amount_paid: 416)
    RecordEvent.log!(@bill, :marked_paid, user: users(:alex))
    sign_in_en users(:alex)
    get household_pending_path(@home)
    assert_select "[data-testid=to-pay-autopaid]", count: 0
  end

  test "the paid notice says which card paid it, as each member may see it" do
    @gas.update!(autopay: true, autopay_payment_method: @card)
    @bill.update!(autopay: true, paid_on: Date.new(2026, 12, 28), amount_paid: 416, payment_method: @card)
    users(:google_only).update!(locale: "en")
    users(:alex).update!(locale: "en")
    @home.memberships.each { NotificationPreference.for(it).update!(bill_paid: true, email: false, web_push: false) }
    NotifyBillsPaidJob.perform_now(@home.id, [ @bill.id ])
    alex = Notification.find_by!(user: users(:alex), kind: "bills_paid")
    other = Notification.find_by!(user: users(:google_only), kind: "bills_paid")
    assert_match(/paid automatically with Pi 錢包 \(/, alex.body)
    assert_match(/paid automatically with Alex's e-wallet \(/, other.body)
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
