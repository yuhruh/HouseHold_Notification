require "test_helper"

# The Spending tab: each person's own spending, the month as a calendar and by kind, the short form
class SpendingsTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    @alex = users(:alex)
    travel_to Time.zone.local(2026, 12, 17, 12)
    SpendingKind.seed_for(@alex, @home)
    @food = kind(@alex, "餐飲")
  end

  def kind(user, name) = @home.spending_kinds.find_by!(user:, name_zh: name)

  def spend(day, amount, kind = @food, user: @alex, note: nil)
    @home.spendings.create!(user:, kind:, spent_on: Date.new(2026, 12, day), amount:, note:)
  end

  test "the month: total, today, each day on the calendar and the kinds" do
    spend(16, 500, kind(@alex, "剪髮"), note: "剪頭髮"); spend(16, 280, note: "晚餐"); spend(17, 120, note: "午餐 便當"); spend(17, 65)
    sign_in_as @alex
    get household_spendings_path(@home)

    assert_response :success
    assert_select "[data-spending-month]", "2026年12月"
    assert_select "[data-spending-summary]", text: /12月 NT\$965.*今天 NT\$185/m
    # A cell's amount has no currency sign (the month total says it); the day's label keeps it
    assert_select "[data-spending-calendar] a[data-spending-day='2026-12-16'][aria-label$='· NT$780'] [data-spending-amount] span.hidden", "780"
    assert_select "[data-spending-calendar] a[data-spending-day='2026-12-18']", 0, "no day after today to pick"
    # Today is shown on a computer; a tapped day opens on a phone too
    assert_select "[data-spending-day='2026-12-17']", text: /午餐 便當/
    assert_select "[data-spending-kinds] a[data-spending-kind=?]", kind(@alex, "剪髮").id.to_s, text: /剪髮.*NT\$500/m
    assert_select "nav[aria-label='主要頁面'] a[aria-current=page][href=?]", household_spendings_path(@home), text: /花費/
  end

  test "a tapped day lists its rows with Add to that day; a kind shows only it" do
    spend(16, 500, kind(@alex, "剪髮")); spend(16, 280)
    sign_in_as @alex
    get household_spendings_path(@home, month: "2026-12", day: "2026-12-16")
    assert_select "section[data-spending-day='2026-12-16']", text: /12月16日.*NT\$780/m
    # Nothing lies over the calendar any more: the day sits under it (a phone) or beside it (a computer)
    assert_select "section[data-spending-day].fixed", 0
    assert_select "[data-spending-calendar] a[data-spending-day='2026-12-16'].ring-blue-600[aria-current=date][data-action='spending-days#pick']"
    # Every day up to today comes with the page, ready to swap in on a tap; none after today
    assert_select "template[data-spending-days-target=template]", 17
    assert_select "template[data-day='2026-12-18']", 0
    assert_select "a[data-spending-add-to='2026-12-16'][href=?]", new_household_spending_path(@home, day: "2026-12-16")

    get household_spendings_path(@home, month: "2026-12", kind: @food.id)
    assert_select "[data-spending-filter]", text: /餐飲/
    assert_select "[data-spending-summary]", text: /餐飲 NT\$280.*共 NT\$780/m
    assert_select "a[data-spending-day='2026-12-16'] [data-spending-amount] span.hidden", "280"
    assert_select "a[data-spending-kind=?][aria-pressed=true]", @food.id.to_s
  end

  test "add: today, the first kind; saved to that day" do
    sign_in_as @alex
    get new_household_spending_path(@home)
    assert_select "input[name='spending[spent_on]'][value='2026-12-17']"
    assert_select "input[name='spending[spending_kind_id]'][value=?][checked]", @food.id.to_s
    assert_select "button[type=submit][disabled]", 1, "Save waits for an amount"
    assert_select "#spending_amount_error[hidden]"

    post household_spendings_path(@home), params: { spending: { amount: "120", note: "午餐", spending_kind_id: @food.id, spent_on: "2026-12-16", payment_method_id: "" } }
    assert_redirected_to household_spendings_path(@home, month: "2026-12", day: "2026-12-16")
    assert_equal [ 120, "午餐", Date.new(2026, 12, 16), @alex ], @home.spendings.last.then { [ it.amount, it.note, it.spent_on, it.user ] }
    follow_redirect!
    assert_select "#notice", /已儲存 午餐 · NT\$120/
  end

  test "a negative amount comes back with the red line under How much and nothing saved" do
    sign_in_as @alex
    assert_no_difference("Spending.count") do
      post household_spendings_path(@home), params: { spending: { amount: "-50", spending_kind_id: @food.id, spent_on: "2026-12-17" } }
    end
    assert_response :unprocessable_content
    assert_select "input#spending_amount.border-red-600[aria-invalid=true][aria-describedby=spending_amount_error]"
    assert_select "#spending_amount_error:not([hidden])", "金額不能是負數"
    assert_select "button[type=submit][disabled]"
  end

  test "a new kind typed in is made and used" do
    sign_in_as @alex
    post household_spendings_path(@home), params: { spending: { amount: "300", spending_kind_id: @food.id, spent_on: "2026-12-17", new_kind: "寵物" } }
    assert_equal "寵物", @home.spendings.last.kind.name_zh
    assert_equal @alex, kind(@alex, "寵物").user
  end

  test "edit and delete your own" do
    lunch = spend(17, 120)
    sign_in_as @alex
    get edit_household_spending_path(@home, lunch)
    assert_select "input#spending_amount[value='120']"
    patch household_spending_path(@home, lunch), params: { spending: { amount: "130" } }
    assert_equal 130, lunch.reload.amount
    delete household_spending_path(@home, lunch)
    assert_not Spending.exists?(lunch.id)
  end

  test "private: another member never sees or changes your spending; a viewer adds their own" do
    lunch = spend(17, 120, note: "Alex's lunch")
    sam = users(:google_only) # a viewer in this household
    sign_in_as sam
    get household_spendings_path(@home)
    assert_response :success
    assert_no_match "Alex's lunch", response.body
    assert_select "[data-spending-summary]", text: /NT\$0/

    get edit_household_spending_path(@home, lunch)
    assert_response :not_found
    patch household_spending_path(@home, lunch), params: { spending: { amount: "1" } }
    assert_response :not_found
    delete household_spending_path(@home, lunch)
    assert_response :not_found
    assert_equal 120, lunch.reload.amount

    post household_spendings_path(@home), params: { spending: { amount: "35", spending_kind_id: kind(sam, "交通").id, spent_on: "2026-12-17" } }
    assert_equal [ sam, 35 ], @home.spendings.last.then { [ it.user, it.amount ] }

    # And a kind of someone else's can't be used
    post household_spendings_path(@home), params: { spending: { amount: "35", spending_kind_id: @food.id, spent_on: "2026-12-17" } }
    assert_response :unprocessable_content
  end

  test "month and year dropdowns: years back to your first spending, the year first in Chinese; ?y=&m= opens that month" do
    @home.spendings.create!(user: @alex, kind: @food, spent_on: Date.new(2023, 4, 2), amount: 99)
    sam = users(:google_only)
    SpendingKind.seed_for(sam, @home)
    @home.spendings.create!(user: sam, kind: kind(sam, "餐飲"), spent_on: Date.new(2015, 1, 1), amount: 1) # another member's: not counted
    sign_in_as @alex
    get household_spendings_path(@home)
    assert_select "form[data-spending-month-pick][method=get][action=?]", household_spendings_path(@home) do
      assert_select "select#spending_pick_year[name=y][data-action='auto-submit#submit'] + select#spending_pick_month[name=m]"
      assert_select "select[name=y] option", [ "2026年", "2025年", "2024年", "2023年" ].size
      assert_select "select[name=y] option[selected][value='2026']", "2026年"
      assert_select "select[name=m] option[selected][value='12']", "12月"
      assert_select "noscript input[type=submit][value=前往]"
    end

    get household_spendings_path(@home, y: "2023", m: "4")
    assert_select "[data-spending-month]", "2023年4月"
    assert_select "[data-spending-calendar] a[data-spending-day='2023-04-02'] [data-spending-amount]", text: /99/
    get household_spendings_path(@home, y: "2019", m: "13")
    assert_select "[data-spending-month]", "2026年12月", "a month that isn't one: this month"

    patch locale_path, params: { locale: "en" }
    get household_spendings_path(@home, month: "2023-04", kind: @food.id)
    assert_select "select#spending_pick_month + select#spending_pick_year"
    assert_select "select[name=m] option[selected]", "Apr"
    assert_select "form[data-spending-month-pick] input[type=hidden][name=kind][value=?]", @food.id.to_s
  end

  test "the key under the calendar: green big days with where they start; amber for a picked kind" do
    hair = kind(@alex, "剪髮")
    spend(1, 100); spend(2, 100); spend(3, 100); spend(4, 1_000)
    spend(2, 400, hair); spend(3, 100, hair)
    sign_in_as @alex
    get household_spendings_path(@home)
    # Days: 1→100, 2→500, 3→200, 4→1000; average 450, big over 675
    assert_select "[data-spending-calendar] a[data-spending-day='2026-12-04'].bg-green-100"
    assert_select "[data-spending-calendar] a[data-spending-day='2026-12-02'].bg-green-100", 0
    assert_select "[data-spending-big-key-month]", text: /花得多的日子（超過 NT\$675）/
    assert_select "[data-spending-big-key-month].text-gray-400", 0
    assert_select "[data-spending-big-key-kind].text-gray-400", text: /所選類別花得多的日子/
    assert_select "[data-spending-big-key]", text: /今天/

    get household_spendings_path(@home, kind: hair.id)
    # 剪髮: 400, 100; average 250, big over 375
    assert_select "[data-spending-calendar] a[data-spending-day='2026-12-02'].bg-amber-100"
    assert_select "[data-spending-big-key-kind]", text: /剪髮花得多的日子（超過 NT\$375）/
    assert_select "[data-spending-big-key-month].text-gray-400", text: /超過 NT\$675/

    get household_spendings_path(@home, month: "2026-11")
    assert_select "[data-spending-big-key]", 0, "no key for a month with nothing spent"
  end

  test "not a member: 404" do
    sign_in_as users(:newbie)
    get household_spendings_path(@home)
    assert_response :not_found
  end
  test "a Note is saved with the spending, shows under its row, and only to you" do
    sign_in_as @alex
    post household_spendings_path(@home), params: { spending: { amount: "1280", note: "生日晚餐", memo: "和 Amy 慶生\n信義區的義大利餐廳", spending_kind_id: @food.id, spent_on: "2026-12-16" } }
    dinner = @home.spendings.sole
    assert_equal "和 Amy 慶生\n信義區的義大利餐廳", dinner.memo

    get household_spendings_path(@home, month: "2026-12", day: "2026-12-16")
    assert_select "a[data-spending-row='#{dinner.id}'] [data-spending-memo]", text: "和 Amy 慶生"

    get edit_household_spending_path(@home, dinner)
    assert_select "textarea[name='spending[memo]']", text: /信義區的義大利餐廳/
    assert_select "#spending_memo_count", "18 / 500"

    patch household_spending_path(@home, dinner), params: { spending: { memo: "字" * 501 } }
    assert_response :unprocessable_content
    assert_select "#spending_memo_error", "備註最多 500 個字"
    assert_select "button[data-spending-form-target=submit][disabled]"
    assert_equal "和 Amy 慶生\n信義區的義大利餐廳", dinner.reload.memo

    sign_in_as users(:google_only)
    get household_spendings_path(@home, month: "2026-12", day: "2026-12-16")
    assert_no_match(/Amy/, response.body)
  end

  test "Paid with: + Add New… adds the method to Payment Methods with the save; a name you have uses that one" do
    sign_in_as @alex
    get new_household_spending_path(@home)
    assert_select "select[name='spending[payment_method_id]'] option[value=new]", "＋ 新增付款方式…"
    assert_select "[data-new-payment-method-target=fields][hidden] input[name='new_payment_method[name]']"

    assert_difference -> { @home.payment_methods.count } do
      post household_spendings_path(@home), params: { spending: { amount: "120", note: "午餐", spending_kind_id: @food.id, spent_on: "2026-12-16", payment_method_id: "new" },
                                                      new_payment_method: { name: "國泰 Cube 卡", kind: "card", last4: "5678" } }
    end
    cube = @home.payment_methods.find_by!(name: "國泰 Cube 卡")
    assert_equal [ "card", "5678" ], [ cube.kind, cube.last4 ]
    assert_equal cube, @home.spendings.sole.payment_method
    follow_redirect!
    assert_match "已將「國泰 Cube 卡 ··5678」加到付款方式。", response.body

    assert_no_difference -> { @home.payment_methods.count } do
      post household_spendings_path(@home), params: { spending: { amount: "60", spending_kind_id: @food.id, spent_on: "2026-12-17", payment_method_id: "new" },
                                                      new_payment_method: { name: " 國泰  cube 卡 ", kind: "other" } }
    end
    assert_equal cube, @home.spendings.order(:id).last.payment_method

    get household_payment_methods_path(@home)
    assert_select "li", text: /國泰 Cube 卡 ··5678/
  end

  test "Paid with: a new method that can't be saved keeps the form, saves neither, and shows why" do
    sign_in_as @alex
    assert_no_difference [ -> { @home.payment_methods.count }, -> { @home.spendings.count } ] do
      post household_spendings_path(@home), params: { spending: { amount: "120", spending_kind_id: @food.id, spent_on: "2026-12-16", payment_method_id: "new" },
                                                      new_payment_method: { name: "", kind: "card" } }
    end
    assert_response :unprocessable_content
    assert_select "[data-spending-base-error]", /新增付款方式/
    assert_select "select[name='spending[payment_method_id]'] option[value=new][selected]"
    assert_select "[data-new-payment-method-target=fields]:not([hidden])"

    # A bad amount with a good new method: nothing is added, and the typed method is still there
    assert_no_difference [ -> { @home.payment_methods.count }, -> { @home.spendings.count } ] do
      post household_spendings_path(@home), params: { spending: { amount: "0", spending_kind_id: @food.id, spent_on: "2026-12-16", payment_method_id: "new" },
                                                      new_payment_method: { name: "LINE Pay", kind: "e_wallet" } }
    end
    assert_response :unprocessable_content
    assert_select "input[name='new_payment_method[name]'][value='LINE Pay']"
  end

  test "Paid with: a viewer has no + Add New…; an archived method stays on its old spending" do
    card = @home.payment_methods.create!(name: "舊卡", kind: "card", user: users(:alex))
    lunch = @home.spendings.create!(user: @alex, kind: @food, spent_on: Date.new(2026, 12, 16), amount: 100, payment_method: card)
    card.update!(archived_at: Time.current)
    sign_in_as @alex
    get edit_household_spending_path(@home, lunch)
    assert_select "select[name='spending[payment_method_id]'] option[value=?][selected]", card.id.to_s

    sign_in_as users(:google_only)
    get new_household_spending_path(@home)
    assert_select "select[name='spending[payment_method_id]'] option[value=new]", 0
  end

  test "Find: folded until opened; words alone look in every year, newest first, grouped by year and month" do
    cash = @home.payment_methods.create!(name: "現金", kind: "cash", user: users(:alex))
    @home.spendings.create!(user: @alex, kind: @food, spent_on: Date.new(2019, 9, 21), amount: 180, note: "牛肉麵", payment_method: cash)
    @home.spendings.create!(user: @alex, kind: @food, spent_on: Date.new(2018, 3, 2), amount: 150, note: "紅燒牛肉麵")
    @home.spendings.create!(user: @alex, kind: kind(@alex, "剪髮"), spent_on: Date.new(2016, 3, 5), amount: 360, note: "聚餐", memo: "巷口牛肉麵店")
    spend(16, 120, note: "午餐 便當")
    sam = users(:google_only)
    SpendingKind.seed_for(sam, @home)
    @home.spendings.create!(user: sam, kind: kind(sam, "餐飲"), spent_on: Date.new(2026, 12, 16), amount: 999, note: "牛肉麵")
    sign_in_as @alex

    get household_spendings_path(@home)
    assert_select "a[data-spending-find-toggle][aria-expanded=false][href*='find=1']"
    assert_select "[data-spending-find]", 0
    assert_select "[data-spending-calendar]"

    get household_spendings_path(@home, find: 1)
    assert_select "[data-spending-find] input[name=q][autofocus]"
    assert_select "[data-spending-find-filters]:not([open])"
    assert_select "[data-spending-find-start]"
    assert_select "[data-spending-calendar]", 0

    get household_spendings_path(@home, find: 1, q: "牛肉麵")
    assert_select "[data-spending-find-scope]", text: /所有的花費.*2016年3月 至今/m
    assert_select "[data-spending-find-total]", text: /找到 3 筆.*平均 NT\$230.*NT\$690/m
    assert_select "[data-spending-find-year]", 3
    assert_select "[data-spending-find-list] h3", 3
    rows = css_select("[data-spending-find-list] li").map(&:text)
    assert_match(/牛肉麵.*現金.*NT\$180/m, rows[0])
    assert_match(/紅燒牛肉麵/, rows[1])
    assert_match(/聚餐.*備註：.*巷口牛肉麵店/m, rows[2], "a Note match shows the note")
    assert_select "[data-spending-find-list] mark", text: "牛肉麵", minimum: 3
    assert_no_match "999", response.body, "another member's spending is never found"

    # An amount, a kind's name and a payment method all match
    get household_spendings_path(@home, find: 1, q: "120")
    assert_select "[data-spending-find-total]", text: /找到 1 筆/
    assert_select "[data-spending-find-list] mark", text: "NT$120"
    get household_spendings_path(@home, find: 1, q: "現金")
    assert_select "[data-spending-find-total]", text: /找到 1 筆/
    get household_spendings_path(@home, find: 1, q: "剪髮")
    assert_select "[data-spending-find-total]", text: /找到 1 筆/

    get household_spendings_path(@home, find: 1, q: "牛肉面")
    assert_select "[data-spending-find-none]", text: /沒有符合「牛肉面」/
  end

  test "Find: filters narrow it, open; a year tile is the same as the year filter; Show more" do
    25.times { |i| @home.spendings.create!(user: @alex, kind: @food, spent_on: Date.new(2019, 1, 1) + i.days, amount: 100 + i, note: "早餐 #{i}") }
    @home.spendings.create!(user: @alex, kind: @food, spent_on: Date.new(2018, 5, 1), amount: 80, note: "早餐")
    sign_in_as @alex

    get household_spendings_path(@home, find: 1, q: "早餐")
    assert_select "[data-spending-find-total]", text: /找到 26 筆/
    assert_select "[data-spending-find-list] li", 20
    assert_select "a[data-spending-find-more]", text: /再顯示 6 筆（還有 6 筆）/
    assert_select "a[data-spending-find-year='2018'][href*='in_year=2018']"

    get household_spendings_path(@home, find: 1, q: "早餐", shown: 40)
    assert_select "[data-spending-find-list] li", 26
    assert_select "a[data-spending-find-more]", 0

    get household_spendings_path(@home, find: 1, q: "早餐", in_year: 2019, min: 120)
    assert_select "[data-spending-find-filters][open]"
    assert_select "input[name=in_year][value='2019'][checked]"
    assert_select "[data-spending-find-scope]", text: /搜尋 2019年.*NT\$120 以上/m
    assert_select "[data-spending-find-total]", text: /找到 5 筆/
    assert_select "[data-spending-find-year]", 0
    assert_select "a[data-spending-find-clear-filters]"

    # Filters with no words
    get household_spendings_path(@home, find: 1, in_year: 2018, kind_id: @food.id)
    assert_select "[data-spending-find-total]", text: /找到 1 筆/
    get household_spendings_path(@home, find: 1, in_month: 5)
    assert_select "[data-spending-find-scope]", text: /每年5月/
  end
end
