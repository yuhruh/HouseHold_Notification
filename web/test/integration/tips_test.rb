require "test_helper"

class TipsTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    Categories::Seed.call(@home)
    @alex = users(:alex)
    @alex.update!(seen_tips: [])
  end

  def tips_on_page
    JSON.parse(css_select("body").first["data-tips-list-value"])
  end

  def bill(paid: false)
    @home.records.create!(record_type: "expense", category: @home.categories.find_by!(name_zh: "水費"), period: Period.parse(2026, "1月-2月"),
                          due_on: Date.current + 3, amount_required: 580, **(paid ? { amount_paid: 580, paid_on: Date.current } : {}))
  end

  test "a tip shown is saved on the account, once, and only a known one" do
    sign_in_as @alex
    patch tip_path("used_one")
    assert_response :no_content
    patch tip_path("used_one")
    patch tip_path("nonsense")
    assert_equal %w[used_one], @alex.reload.seen_tips
  end

  test "each page lists its tips, auto until seen; Bills' own tip only shows from ?" do
    sign_in_as @alex
    get household_pending_path(@home)
    assert_equal [ [ "bills", false ], [ "new", true ] ], tips_on_page.map { [ it["key"], it["auto"] ] }
    assert_select "header button[data-action='tips#replay'][aria-label=這一頁的提示]", "?"
    assert_select "header [role=tooltip]", "提示"
    assert_select "[data-tip=new]", 2 # the tab bar's New on a phone, the header's on a computer

    @alex.see_tip!("new")
    get household_supplies_path(@home)
    assert_equal [ [ "used_one", true ], [ "new", false ] ], tips_on_page.map { [ it["key"], it["auto"] ] }

    get household_dashboard_path(@home)
    assert_equal %w[analysis new], tips_on_page.map { it["key"] }
    assert_select "a[data-tip=analysis]"
  end

  test "an unpaid bill points at Record Payment; a paid one has no such tip" do
    sign_in_as @alex
    unpaid = bill
    get household_record_path(@home, unpaid)
    assert_equal %w[record_payment new], tips_on_page.map { it["key"] }
    assert_select "a[data-tip=record_payment]", /記錄繳費/

    get household_record_path(@home, bill(paid: true))
    assert_equal %w[new], tips_on_page.map { it["key"] }
  end

  test "pages with no tips have no ?; a viewer gets no New or −1 tips" do
    sign_in_as @alex
    get new_household_record_path(@home)
    assert_equal [], tips_on_page
    assert_select "header button[data-action='tips#replay']", 0

    sign_in_as users(:google_only)
    get household_supplies_path(@home)
    assert_equal [], tips_on_page
    get household_pending_path(@home)
    assert_equal %w[bills], tips_on_page.map { it["key"] }
  end

  test "the New sheet says Bill vs Supply until Got it" do
    sign_in_as @alex
    get household_pending_path(@home)
    assert_select "dialog [data-tip-note]", /兩種東西/ do
      assert_select "button[data-action='tips#dismiss'][data-tips-key-param=new_sheet]", "知道了"
    end

    @alex.see_tip!("new_sheet")
    get household_pending_path(@home)
    assert_select "dialog [data-tip-note]", 0
  end

  test "Bills with no bills at all say how to add the first one" do
    sign_in_as @alex
    get household_pending_path(@home)
    assert_select "[data-empty-hint]", /還沒有帳單.*點「新增」，再點「帳單」/m
    get household_records_path(@home)
    assert_select "[data-empty-hint]", /還沒有記錄/

    bill(paid: true)
    get household_pending_path(@home)
    assert_select "[data-empty-hint]", 0
    assert_select "[data-testid=to-pay-summary]", "目前沒有要繳的帳單"

    sign_in_as users(:google_only)
    @home.records.destroy_all
    get household_pending_path(@home)
    assert_select "[data-empty-hint]", /還沒有帳單/
    assert_select "[data-empty-hint]", text: /點「新增」/, count: 0
  end
end
