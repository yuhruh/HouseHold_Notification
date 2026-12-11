require "test_helper"

# History › tap a "Used 1" line: the −1 went on the wrong brand (奢華鮪魚 instead of 雞肉, the box in
# use), long after the toast's 8-second Undo. The line opens "Which one did you use?", Save moves it
# to the box picked and the numbers follow; Remove is only offered on the newest change
class SupplyFixTest < ActionDispatch::IntegrationTest
  CHICKEN = "雞肉 + 日本蟹肉".freeze
  TUNA = "奢華鮪魚 + 龍蝦".freeze

  setup do
    @home = households(:home)
    Categories::Seed.call(@home)
    sign_in_as users(:alex)
    travel_to ActiveSupport::TimeZone[@home.time_zone].now.noon
    @supply = @home.supplies.create!(name: "INABA CIAO 肉泥", kind: "toiletries", unit: "pack", level: 0)
    buy = ->(product, expires) { Supplies::LogPurchase.call(@supply, { quantity: 6, total_price: 167, purchased_on: @home.today - 15, left_before: 0, product_name: product, expires_on: expires }, user: nil) }
    travel(-15.days) { buy.(CHICKEN, @home.today + 400) }
    travel(-15.days + 1.minute) { Supplies::LogPurchase.call(@supply, { quantity: 6, total_price: 170, purchased_on: @home.today - 15, left_before: 6, product_name: TUNA, expires_on: @home.today + 480 }, user: nil) }
    3.times { |i| travel(-10.days + i.days) { Supplies::RecordCount.used_one(@supply.reload, user: nil, product: CHICKEN) } }
    @wrong = travel(-1.day) { Supplies::RecordCount.used_one(@supply.reload, user: nil, product: TUNA) }
  end

  def left_by_brand = @supply.reload.brands.list.to_h { [ it.key, it.known ] }

  test "a Used 1 line opens Which one did you use?; Save moves it to the other box and the numbers follow" do
    assert_equal({ CHICKEN => 3, TUNA => 5 }, left_by_brand)

    get household_supply_path(@home, @supply)
    assert_select "#history_supply_#{@supply.id} a[data-fix-line='#{@wrong.id}'][data-turbo-frame=modal][href=?]",
                  edit_household_supply_count_path(@home, @supply, @wrong), text: /用掉 1/
    assert_select "#history_supply_#{@supply.id} a[data-fix-line]", 4, "every −1 line can be fixed"

    get edit_household_supply_count_path(@home, @supply, @wrong)
    assert_select "h1, h2", /用掉 1/
    assert_select "legend", "用掉的是哪一個？"
    assert_select "label[data-fix-choice]", 2
    assert_select "label[data-fix-choice] input[type=radio][checked]", 1
    assert_select "label", text: /#{Regexp.escape(TUNA)}.*目前記在這/m
    assert_select "label", text: /#{Regexp.escape(CHICKEN)}.*當天剩 3 包/m
    assert_select "button", text: /復原這筆「用掉 1」.*按錯了？加回 1 · 剩 9 包/m
    assert_select "p", text: /只有這一盒/, count: 0

    chicken = @supply.purchases.find_by!(product_name: CHICKEN)
    patch household_supply_count_path(@home, @supply, @wrong), params: { lot: chicken.id }
    assert_redirected_to household_supply_path(@home, @supply, history: "open", anchor: "history_supply_#{@supply.id}")
    assert_equal({ CHICKEN => 2, TUNA => 6 }, left_by_brand)
    assert_equal 8, @supply.reload.level, "the item's count doesn't change"
    assert_equal [ CHICKEN, chicken.id, false ], @wrong.reload.then { [ it.used_product, it.used_purchase_id, it.used_no_purchase ] }

    follow_redirect!
    assert_select ".flash, [role=status], [role=alert], main", /已把 .* 的「用掉 1」改到 #{Regexp.escape(CHICKEN)}/
    assert_select "details#history_supply_#{@supply.id}[open]"
  end

  test "from the dialog the page updates in place: History stays open, the dialog closes, a toast says what moved" do
    chicken = @supply.purchases.find_by!(product_name: CHICKEN)
    patch household_supply_count_path(@home, @supply, @wrong), params: { lot: chicken.id }, as: :turbo_stream
    assert_response :success
    assert_select "turbo-stream[action=replace][target=history_supply_#{@supply.id}] template details[open]"
    assert_select "turbo-stream[action=replace][target=modal] template turbo-frame#modal:not([src])"
    assert_select "turbo-stream[target=supply_toast] template", /已把 .* 的「用掉 1」改到 #{Regexp.escape(CHICKEN)}/
    assert_select "turbo-stream[target=supply_toast] template form", 0, "no Undo: tap the line again to change it back"

    patch household_supply_count_path(@home, @supply, @wrong), params: { remove: 1 }, as: :turbo_stream
    assert_select "turbo-stream[target=supply_toast] template", /已復原 · 剩 ~?\d+ 包/
  end

  test "an older line can move but not be removed; the newest can be removed" do
    older = @supply.counts.where(used_product: CHICKEN).order(:counted_at).last
    get edit_household_supply_count_path(@home, @supply, older)
    assert_select "button", text: /復原這筆/, count: 0
    patch household_supply_count_path(@home, @supply, older), params: { remove: 1 }
    assert SupplyCount.exists?(older.id)

    patch household_supply_count_path(@home, @supply, @wrong), params: { remove: 1 }
    assert_not SupplyCount.exists?(@wrong.id)
    assert_equal({ CHICKEN => 3, TUNA => 6 }, left_by_brand)
    assert_equal 9, @supply.reload.level
  end

  test "the newest line with only one box: Undo and Cancel, no sentence; an older one says it's too late to undo" do
    chicken = @supply.purchases.find_by!(product_name: CHICKEN)
    patch household_supply_count_path(@home, @supply, @wrong), params: { lot: chicken.id }
    2.times { Supplies::RecordCount.used_one(@supply.reload, user: nil, product: CHICKEN) }
    2.times { Supplies::RecordCount.used_one(@supply.reload, user: nil, product: TUNA) }
    newest = @supply.counts.order(:counted_at, :id).last
    get edit_household_supply_count_path(@home, @supply, newest)
    assert_select "label[data-fix-choice]", 0
    assert_select "button", text: /復原這筆「用掉 1」.*按錯了？加回 1 · 剩 5 包/m
    assert_select "p", text: /只有這一盒/, count: 0
    assert_select "button", text: "取消"

    older = @supply.counts.order(:counted_at, :id)[-2]
    get edit_household_supply_count_path(@home, @supply, older)
    assert_select "label[data-fix-choice]", 0
    assert_select "button", text: /復原這筆/, count: 0
    assert_select "p", "已經不能復原：這一筆之後還有其他記錄。數量不對的話，請在品項頁更新數量。"
    assert_select "a", text: "關閉"
  end

  test "only the boxes that had some left that day are offered" do
    first = @supply.counts.order(:counted_at).first
    get edit_household_supply_count_path(@home, @supply, first)
    assert_select "label[data-fix-choice]", 2
    patch household_supply_count_path(@home, @supply, first), params: { lot: "999999" }
    assert_equal "那一盒當天已經沒有剩了，請重新選。", flash[:alert]
  end

  test "a viewer sees History lines but can't open or save a fix" do
    sign_in_as users(:google_only)
    get household_supply_path(@home, @supply)
    assert_select "a[data-fix-line]", 0
    get edit_household_supply_count_path(@home, @supply, @wrong)
    assert_response :forbidden
    patch household_supply_count_path(@home, @supply, @wrong), params: { lot: "x" }
    assert_response :forbidden
  end

  test "a Used 3 line: its title, Undo puts all 3 back, and it moves only to a box that had 3" do
    used3 = Supplies::RecordCount.used_one(@supply.reload, user: nil, amount: 3, product: TUNA)
    assert_equal({ CHICKEN => 3, TUNA => 2 }, left_by_brand)

    get household_supply_path(@home, @supply)
    assert_select "#history_supply_#{@supply.id} a[data-fix-line='#{used3.id}']", text: /用掉 3/

    get edit_household_supply_count_path(@home, @supply, used3)
    assert_select "h1, h2", /用掉 3/
    assert_select "label[data-fix-choice]", 2, "雞肉 had 3 that day"
    assert_select "button", text: /復原這筆「用掉 3」.*按錯了？加回 3 · 剩 8 包/m

    chicken = @supply.purchases.find_by!(product_name: CHICKEN)
    patch household_supply_count_path(@home, @supply, used3), params: { lot: chicken.id }, as: :turbo_stream
    assert_response :success
    assert_match "已把 #{I18n.l(used3.at.to_date, format: :supply_day, locale: :"zh-TW")} 的「用掉 3」改到 #{CHICKEN}", response.body
    assert_equal({ TUNA => 5 }, left_by_brand, "all 3 moved")

    patch household_supply_count_path(@home, @supply, used3), params: { remove: 1 }, as: :turbo_stream
    assert_equal 8, @supply.reload.level
    assert_equal({ CHICKEN => 3, TUNA => 5 }, left_by_brand)
  end

  test "a box with fewer left than the line used is not offered, and a made-up box is refused" do
    Supplies::RecordCount.used_one(@supply.reload, user: nil, product: CHICKEN)
    used3 = Supplies::RecordCount.used_one(@supply.reload, user: nil, amount: 3, product: TUNA)
    assert_equal({ CHICKEN => 2, TUNA => 2 }, left_by_brand)

    get edit_household_supply_count_path(@home, @supply, used3)
    assert_select "label[data-fix-choice]", 0, "雞肉 had only 2: no choice to make"
    assert_select "button", text: /復原這筆「用掉 3」/

    chicken = @supply.purchases.find_by!(product_name: CHICKEN)
    [ chicken.id, "999999", "-1" ].each do |lot|
      patch household_supply_count_path(@home, @supply, used3), params: { lot: }, as: :turbo_stream
      assert_response :unprocessable_content
    end
    assert_equal({ CHICKEN => 2, TUNA => 2 }, left_by_brand)
  end
end
