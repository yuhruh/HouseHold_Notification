require "test_helper"

# My spending › Import from another app, from a CWMoney backup (a made-up one, test/test_helpers)
class SpendingImportsTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    @alex = users(:alex)
    travel_to Time.zone.local(2026, 12, 20, 12)
    SpendingKind.seed_for(@alex, @home)
    @food = @home.spending_kinds.find_by!(user: @alex, name_zh: "餐飲")
  end

  def upload(path = cwmoney_backup, name: "cwmoney_ex2_db_en_20260201.iDB")
    post household_spending_imports_path(@home), params: { file: cwmoney_upload(path, name:) }
  end

  def import_all(path = cwmoney_backup)
    upload(path)
    import = @home.spending_imports.where(user: @alex).pending.sole
    post commit_household_spending_import_path(@home, import)
    import.reload
  end

  test "My spending offers the import beside Add, empty month or not" do
    sign_in_as @alex
    get household_spendings_path(@home)
    assert_select "a[data-spending-import-link][aria-label='從其他 App 匯入'][href=?]", new_household_spending_import_path(@home), text: "匯入"
    assert_select "[data-spending-month-bar]:has(a[data-spending-import-link]):has(> a[data-spending-add])"
    @home.spendings.create!(user: @alex, kind: @food, spent_on: Date.new(2026, 12, 19), amount: 100)
    get household_spendings_path(@home)
    assert_select "[data-spending-month-bar]:has(a[data-spending-import-link]):has(> a[data-spending-add])"
    get new_household_spending_import_path(@home)
    assert_select "a[href=?]", household_spendings_path(@home), text: "‹ 回到花費"
    assert_select "[data-spending-import-new]", text: /記帳城市.*備份.*下載.*寄給自己/m
    assert_select "input[type=file][name=file]"
  end

  test "upload → 1 Kinds → 2 Paid with → 3 Check → Import → My spending with the ✓ line → Undo" do
    sign_in_as @alex
    patch locale_path, params: { locale: "en" }
    upload
    import = @home.spending_imports.sole
    assert_redirected_to household_spending_import_path(@home, import)
    assert_equal 10, import.rows.size
    assert_equal({ "income" => 1, "zero" => 1 }, import.skipped)

    follow_redirect!
    assert_select "[aria-current=step]", text: /Kinds/
    assert_select "[data-import-kind='1'] select option[selected][value=?]", @food.id.to_s
    assert_select "[data-import-kind='3'] select option[selected][value=new]", text: /New kind: 寵物/
    assert_select "[data-import-kind='4'] select option[selected][value=?]", @home.spending_kinds.find_by!(user: @alex, name_zh: "其他").id.to_s
    patch household_spending_import_path(@home, import, step: "kinds"), params: { choices: { kinds: { "4" => @food.id } } }
    assert_redirected_to household_spending_import_path(@home, import, step: "accounts")

    follow_redirect!
    assert_select "[data-import-account='1'] select option[selected][value=new]", text: /New: 現金/
    assert_select "[data-foreign-account='3']", text: /外幣帳戶.*22.5/
    patch household_spending_import_path(@home, import, step: "accounts"), params: { choices: { accounts: { "2" => "none" } } }

    follow_redirect!
    assert_select "[data-count=to_import] dd", "10"
    assert_select "[data-import-summary]", text: /From Jan 5, 2026 to Jan 31, 2026.*New kinds: 寵物.*New payment methods: 現金、外幣帳戶/m
    assert_select "[data-import-left-out]", text: /1 with nothing paid.*1 income/m
    assert_select "button[data-import-commit]", "Import 10 spendings"

    assert_difference -> { @home.spendings.count } => 10, -> { @home.payment_methods.count } => 2, -> { @home.spending_kinds.count } => 1 do
      post commit_household_spending_import_path(@home, import)
    end
    assert_redirected_to household_spendings_path(@home, imported: import.id, month: "2026-01")
    mine = @home.spendings.where(spending_import: import).order(:spent_on, :id)
    assert mine.all? { it.user == @alex && it.currency == @home.default_currency }
    lunch = mine.first
    assert_equal [ @food, "午餐 · 便當", BigDecimal("120"), "現金" ], [ lunch.kind, lunch.note, lunch.amount, lunch.payment_method.name ]
    invoice = mine.find_by(spent_on: Date.new(2026, 1, 12))
    assert_equal [ @food, nil ], [ invoice.kind, invoice.payment_method ]
    assert_match "AB12345678", invoice.memo
    foreign = mine.find_by(spent_on: Date.new(2026, 1, 14))
    assert_equal BigDecimal("450"), foreign.amount
    assert_match "20.0", foreign.memo
    long = mine.find_by(spent_on: Date.new(2026, 1, 20))
    assert_equal 60, long.note.length
    assert_predicate long.memo, :present?
    assert_equal BigDecimal("99.5"), mine.find_by(spent_on: Date.new(2026, 1, 15)).amount

    follow_redirect!
    assert_select "[data-spending-imported]", text: /10 spendings imported from CWMoney/ do
      assert_select "button", "Undo this import"
    end

    assert_difference -> { @home.spendings.count } => -10, -> { @home.payment_methods.count } => -2, -> { @home.spending_kinds.count } => -1 do
      post undo_household_spending_import_path(@home, import)
    end
    assert_predicate import.reload, :undone?
    follow_redirect!
    assert_select "[data-spending-imported]", 0
  end

  test "the same file again stops at once and shows what it brought; after Undo it can come in again" do
    sign_in_as @alex
    path = cwmoney_backup
    import = import_all(path)

    assert_no_difference -> { @home.spending_imports.count } do
      upload(path, name: "renamed.iDB")
    end
    assert_response :unprocessable_content
    assert_select "[data-spending-import-already] [role=alert]", text: /已經匯入過.*cwmoney_ex2_db_en_20260201.iDB.*10 筆/m
    first = import.spendings.order(:spent_on, :id).first
    assert_select "[data-existing-spending='#{first.id}']", text: /NT\$120.*午餐 · 便當/m
    assert_select "a[href=?]", household_spendings_path(@home, month: "2026-01", day: "2026-01-05"), text: /到我的花費看看/

    post undo_household_spending_import_path(@home, import)
    upload(path)
    assert_response :redirect
  end

  test "a newer backup brings only what's new: the old records are already imported" do
    sign_in_as @alex
    import_all
    newer = cwmoney_records + [ [ "200", Date.new(2026, 2, 3), 1, 2, 1, "", "1", ",", "1" ] ]
    upload(cwmoney_backup(newer))
    second = @home.spending_imports.pending.sole
    get household_spending_import_path(@home, second, step: "check")
    assert_select "[data-count=to_import] dd", "1"
    assert_select "[data-count=already] dd", "10"
    assert_select "[data-import-already]", text: /10 筆已經匯入過/
    assert_select "[data-already-spending]", 10

    assert_difference -> { @home.spendings.count } => 1 do
      post commit_household_spending_import_path(@home, second)
    end
    # Committing twice adds nothing again
    assert_no_difference -> { @home.spendings.count } do
      post commit_household_spending_import_path(@home, second)
    end
  end

  test "a spending typed here on the same day for the same amount may be a repeat: shown side by side, left out unless ticked" do
    typed = @home.spendings.create!(user: @alex, kind: @food, spent_on: Date.new(2026, 1, 5), amount: 120, note: "便當")
    sign_in_as @alex
    upload
    import = @home.spending_imports.sole
    get household_spending_import_path(@home, import, step: "check")
    assert_select "[data-count=to_import] dd", "9"
    assert_select "[data-import-maybe] [data-maybe]", 1 do
      assert_select "[data-existing-spending='#{typed.id}']", text: /便當/
      assert_select "input[type=checkbox]:not([checked])"
    end

    key = import.rows.first["key"]
    assert_difference -> { @home.spendings.count } => 10 do
      post commit_household_spending_import_path(@home, import), params: { choices: { maybe: [ "", key ] } }
    end
  end

  test "a file that isn't a CWMoney backup says why; nothing is kept" do
    sign_in_as @alex
    bad = Tempfile.new("x").tap { it.write("hello"); it.flush }
    assert_no_difference -> { SpendingImport.count } do
      post household_spending_imports_path(@home), params: { file: Rack::Test::UploadedFile.new(bad.path, "application/octet-stream", original_filename: "x.iDB") }
    end
    assert_response :unprocessable_content
    assert_select "[data-spending-import-failed]", text: /不是記帳城市的備份/

    other = scooter_helper_backup
    post household_spending_imports_path(@home), params: { file: backup_upload(other) }
    assert_select "[data-spending-import-failed]", text: /格式不像/
  end

  test "Undo only for the latest import, and not once one of its spendings was edited" do
    sign_in_as @alex
    first = import_all
    travel 1.minute
    second = import_all(cwmoney_backup(cwmoney_records + [ [ "200", Date.new(2026, 2, 3), 1, 2, 1, "", "1", ",", "1" ] ]))
    assert_no_difference -> { @home.spendings.count } do
      post undo_household_spending_import_path(@home, first)
    end
    assert_equal "只能復原你最近一次的匯入。", flash[:alert]

    travel 1.minute
    second.spendings.first.update!(note: "改過")
    get household_spendings_path(@home, imported: second.id)
    assert_select "[data-spending-imported] button", 0
    post undo_household_spending_import_path(@home, second)
    assert_match "不能整批復原", flash[:alert]
  end

  test "an import is the person's own: another member can't see or undo it, and a viewer imports their own" do
    sign_in_as @alex
    import = import_all
    sign_in_as users(:google_only)
    post undo_household_spending_import_path(@home, import)
    assert_response :not_found
    get household_spending_import_path(@home, import)
    assert_redirected_to new_household_spending_import_path(@home)
  end

  test "a preview over an hour old is gone" do
    sign_in_as @alex
    upload
    import = @home.spending_imports.sole
    travel 61.minutes
    get household_spending_import_path(@home, import)
    assert_redirected_to new_household_spending_import_path(@home)
  end
end
