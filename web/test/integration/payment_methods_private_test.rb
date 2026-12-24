require "test_helper"

# Payment methods are each member's own: Settings and every Paid with menu list only yours; a bill paid
# with another member's shows whose it is and its kind ("Alex's card"), never its name or last digits; nobody opens, edits or
# picks another member's. Methods made before this went to the member who used them most (AssignOwners)
class PaymentMethodsPrivateTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    @alex = users(:alex)
    @rita = users(:newbie)
    @rita.update!(display_name: "Rita")
    @home.memberships.create!(user: @rita, role: "co_owner")
    Categories::Seed.call(@home)
    @water = @home.categories.find_by!(name_zh: "水費")
    @alex_card = @home.payment_methods.create!(name: "Blue card", kind: "card", last4: "1234", user: @alex)
    @rita_card = @home.payment_methods.create!(name: "Green card", kind: "card", last4: "5678", user: @rita)
  end

  def bill(**attrs)
    @home.records.create!(record_type: "expense", category: @water, period: Period.parse(2026, "1月"), amount_required: 500,
                          amount_paid: 500, paid_on: Date.new(2026, 2, 1), created_by: @alex, **attrs)
  end

  test "each member's Settings lists only their own, with the only-you line" do
    sign_in_as @rita
    get household_payment_methods_path(@home)
    assert_select "h1", /我的付款方式/
    assert_select "[data-only-yours]", "🔒 只有你看得到這些。其他成員有自己的付款方式：Alex 用卡付的帳單會顯示「Alex 的卡」，不會顯示卡名或號碼。"
    assert_select "li[data-payment-method='#{@rita_card.id}']", 1
    assert_select "li[data-payment-method='#{@alex_card.id}']", 0
    assert_no_match "Blue card", response.body

    sign_in_as @alex
    get household_payment_methods_path(@home)
    assert_select "li[data-payment-method='#{@alex_card.id}']", 1
    assert_select "li[data-payment-method='#{@rita_card.id}']", 0
  end

  test "a bill Alex paid shows Rita “Alex 的卡”, never the card; her Paid with menu keeps it unless she picks hers" do
    record = bill(payment_method: @alex_card)
    sign_in_as @rita
    get household_record_path(@home, record)
    assert_match "Alex 的卡", response.body
    assert_no_match(/Blue card|1234/, response.body)

    get edit_household_record_path(@home, record, pay: 1)
    assert_select "select[name='record[payment_method_id]'] option[value='#{@alex_card.id}'][selected]", "Alex 的卡"
    assert_select "select[name='record[payment_method_id]'] option[value='#{@rita_card.id}']", /Green card/
    assert_no_match(/Blue card/, response.body)

    patch household_record_path(@home, record), params: { record: { payment_method_id: @alex_card.id, details: "kept", lock_version: record.lock_version } }
    assert_equal @alex_card, record.reload.payment_method, "saving without picking keeps Alex's method"
  end

  test "Rita can't open, edit, archive or delete Alex's method, nor pick it by its id" do
    sign_in_as @rita
    get edit_household_payment_method_path(@home, @alex_card)
    assert_response :not_found
    patch household_payment_method_path(@home, @alex_card), params: { payment_method: { name: "Mine now" } }
    assert_response :not_found
    post archive_household_payment_method_path(@home, @alex_card)
    assert_response :not_found
    delete household_payment_method_path(@home, @alex_card)
    assert_response :not_found
    assert_equal "Blue card", @alex_card.reload.name
    assert_nil @alex_card.archived_at

    record = bill(payment_method: nil)
    patch household_record_path(@home, record), params: { record: { payment_method_id: @alex_card.id, lock_version: record.lock_version } }
    assert_nil record.reload.payment_method, "another member's method can't be given to a bill"
  end

  test "a method added in Settings or with “+ New payment method…” is yours" do
    sign_in_as @rita
    post household_payment_methods_path(@home), params: { payment_method: { name: "LINE Pay", kind: "e_wallet" } }
    assert_equal @rita, @home.payment_methods.find_by!(name: "LINE Pay").user

    record = bill(payment_method: nil)
    patch household_record_path(@home, record), params: { record: { payment_method_id: "new", lock_version: record.lock_version },
                                                         new_payment_method: { name: "Blue card", kind: "card", last4: "9999" } }
    made = record.reload.payment_method
    assert_not_equal @alex_card, made, "the same name as Alex's makes Rita her own"
    assert_equal @rita, made.user
  end

  test "Edit › Belongs To gives a method to another member: it leaves your list and theirs gets it" do
    sign_in_as @rita
    get edit_household_payment_method_path(@home, @rita_card)
    assert_equal %w[你 Alex], css_select("select[name='payment_method[user_id]'] option").map(&:text)
    patch household_payment_method_path(@home, @rita_card), params: { payment_method: { name: "Green card", user_id: @alex.id } }
    assert_redirected_to household_payment_methods_path(@home)
    assert_equal @alex, @rita_card.reload.user
    follow_redirect!
    assert_select "li[data-payment-method='#{@rita_card.id}']", 0

    sign_in_as @alex
    patch household_payment_method_path(@home, @alex_card), params: { payment_method: { name: "Blue card", user_id: users(:google_only).id } }
    assert_equal @alex, @alex_card.reload.user, "a viewer can't be given one"
  end

  test "Analysis groups another member's methods as one slice, and its drill-down lists their bills" do
    bill(payment_method: @alex_card)
    bill(payment_method: @rita_card, amount_paid: 300, amount_required: 300)
    query = DashboardQuery.new(@home, year: 2026, currency: "TWD")
    groups = query.by_payment_method(viewer: @rita)
    assert_equal [ [ "Alex 的付款方式", 500 ], [ @rita_card.label, 300 ] ], groups.map { |m, v| [ m.respond_to?(:label) ? m.label : m.name, v.to_i ] }
    assert_equal 500, query.total(payment_method_id: "u#{@alex.id}").to_i
  end

  test "existing methods go to who used them most; the page says so once until “They're mine”" do
    stray = @home.payment_methods.create!(name: "Cash", kind: "cash")
    used = @home.payment_methods.create!(name: "Bank", kind: "bank")
    bill(payment_method: used, created_by: @rita)
    PaymentMethods::AssignOwners.call
    assert_equal [ @rita, true ], [ used.reload.user, used.auto_assigned ]
    assert_equal [ @alex, true ], [ stray.reload.user, stray.auto_assigned ], "nobody used it: the household's owner"
    assert_not @alex_card.reload.auto_assigned, "one with an owner already is left alone"

    sign_in_as @rita
    get household_payment_methods_path(@home)
    assert_select "[data-picked-for-you]", /這 1 個是你用得最多的/
    post looks_right_household_payment_methods_path(@home)
    follow_redirect!
    assert_select "[data-picked-for-you]", 0
    assert_select "[data-mine-kept]", /這 1 個都是你的了/
    assert_select "#notice", 0, "the ✓ line is in the box's place, not the notice at the top"
    assert_not used.reload.auto_assigned
    get household_payment_methods_path(@home)
    assert_select "[data-mine-kept]", 0, "only once"
  end

  test "alone in the household, the 🔒 line has no example" do
    sign_in_as users(:google_only)
    get household_payment_methods_path(households(:parents))
    assert_select "[data-only-yours]", "🔒 只有你看得到這些。"
  end
end
