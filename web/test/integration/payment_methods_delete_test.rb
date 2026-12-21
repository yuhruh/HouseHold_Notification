require "test_helper"

# Settings › Payment Methods: Delete on every row. One never used is deleted after the browser asks; a used
# one opens a line saying what has it, with Archive instead. Only owners and co-owners see it
class PaymentMethodsDeleteTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    @alex = users(:alex)
    Categories::Seed.call(@home)
    @water = @home.categories.find_by!(name_zh: "水費")
    @test_card = @home.payment_methods.create!(name: "test", kind: "card", last4: "3344", user: users(:alex))
    @bank = @home.payment_methods.create!(name: "中信轉帳", kind: "bank", user: users(:alex))
    2.times { @home.records.create!(record_type: "expense", category: @water, period: Period.parse(2026, "1月"), payment_method: @bank) }
    SpendingKind.seed_for(@alex, @home)
    @home.spendings.create!(user: @alex, kind: @home.spending_kinds.where(user: @alex).first, spent_on: Date.new(2026, 12, 16), amount: 120, payment_method: @bank)
  end

  test "a never-used method: Delete asks, then it's gone from the list and the keyword pointing at it goes too" do
    keyword = @home.payment_keywords.create!(keyword: "test", payment_method: @test_card)
    sign_in_as @alex
    get household_payment_methods_path(@home)
    assert_select "li[data-payment-method='#{@test_card.id}'] form[action=?][data-turbo-confirm=?]",
                  household_payment_method_path(@home, @test_card), "要刪除「test ··3344」嗎？它從沒用過，其他資料都不會變。刪除後無法復原。"
    assert_select "li[data-payment-method='#{@test_card.id}'] [data-payment-method-why]", 0

    delete household_payment_method_path(@home, @test_card)
    assert_redirected_to household_payment_methods_path(@home)
    assert_equal "已刪除「test ··3344」。", flash[:notice]
    assert_not PaymentMethod.exists?(@test_card.id)
    assert_not PaymentKeyword.exists?(keyword.id), "asked about again, not turned into skip"
  end

  test "a used method: Delete opens why, with Archive instead; deleting it anyway is refused" do
    sign_in_as @alex
    get household_payment_methods_path(@home)
    row = "li[data-payment-method='#{@bank.id}']"
    assert_select "#{row} button[type=button][data-action^='reveal#show']", /刪除/
    assert_select "#{row} [data-payment-method-why][hidden]" do
      assert_select "p", "「中信轉帳」不能刪除：2 筆帳單、1 筆花費用了它。"
      assert_select "form[action=?] button", archive_household_payment_method_path(@home, @bank), /封存「中信轉帳」/
      assert_select "button[data-action='reveal#hide']", "先保留"
    end

    # Used since the page was shown: nothing is deleted
    assert_no_difference -> { @home.payment_methods.count } do
      delete household_payment_method_path(@home, @bank)
    end
    assert_equal "「中信轉帳」現在有在使用，所以沒有刪除。可以改成封存。", flash[:alert]

    @bank.update!(archived_at: Time.current)
    get household_payment_methods_path(@home)
    assert_select "#{row} [data-payment-method-why]", /已經封存/
    assert_select "#{row} [data-payment-method-why] form[action=?]", archive_household_payment_method_path(@home, @bank), 0
  end

  test "fill-ups, repeating bills and utility accounts count as used too" do
    assert_equal({ @bank.id => { records: 2, spendings: 1 } }, PaymentMethod.uses_by_id(@home, viewer: @alex))
    assert @bank.used?
    assert_not @test_card.used?
    PaymentMethod::USES.each { |use| assert PaymentMethod.reflect_on_association(use), use }
  end

  test "another member's spending is private: it keeps a method from being deleted but is never counted" do
    sam = users(:google_only)
    SpendingKind.seed_for(sam, @home)
    3.times { @home.spendings.create!(user: sam, kind: @home.spending_kinds.where(user: sam).first, spent_on: Date.new(2026, 12, 16), amount: 9_999, payment_method: @bank) }
    @home.spendings.create!(user: sam, kind: @home.spending_kinds.where(user: sam).first, spent_on: Date.new(2026, 12, 16), amount: 50, payment_method: @test_card)
    assert_equal({ records: 2, spendings: 1, others_spendings: 1 }, PaymentMethod.uses_by_id(@home, viewer: @alex)[@bank.id])

    sign_in_as @alex
    get household_payment_methods_path(@home)
    assert_select "li[data-payment-method='#{@bank.id}'] [data-payment-method-why] p", "「中信轉帳」不能刪除：2 筆帳單、1 筆花費、其他成員的花費用了它。"
    assert_select "li[data-payment-method='#{@test_card.id}'] [data-payment-method-why] p", "「test ··3344」不能刪除：其他成員的花費用了它。"
    assert_no_match(/4 筆花費|3 筆花費/, response.body)
    assert_no_difference -> { @home.payment_methods.count } do
      delete household_payment_method_path(@home, @test_card)
    end
  end

  test "a viewer sees no Delete and can't delete: another member's method isn't even found" do
    sign_in_as users(:google_only)
    get household_payment_methods_path(@home)
    assert_select "[data-payment-method-delete]", 0
    delete household_payment_method_path(@home, @test_card)
    assert_response :not_found
    assert PaymentMethod.exists?(@test_card.id)
  end
end
