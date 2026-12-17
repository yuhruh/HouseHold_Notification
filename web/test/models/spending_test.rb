require "test_helper"

class SpendingTest < ActiveSupport::TestCase
  setup do
    @home = households(:home)
    @alex = users(:alex)
    SpendingKind.seed_for(@alex, @home)
    @food = @home.spending_kinds.find_by!(user: @alex, name_zh: "餐飲")
  end

  def spend(amount, **attrs) = @home.spendings.new(user: @alex, kind: @food, spent_on: Date.new(2026, 12, 17), amount:, **attrs)

  test "a lunch saves in the household's currency" do
    spending = spend(120, note: " 午餐  便當 ")
    assert spending.save
    assert_equal [ "TWD", "午餐 便當", "午餐 便當" ], [ spending.currency, spending.note, spending.label ]
  end

  test "with no note the row says its kind" do
    assert_equal "餐飲", spend(65).label
  end

  test "a negative amount is refused with its own words" do
    spending = spend(-50)
    assert_not spending.valid?
    assert_equal [ "金額不能是負數" ], spending.errors[:amount]
    I18n.with_locale(:en) { spending.validate; assert_equal [ "Amount can't be less than 0" ], spending.errors[:amount] }
  end

  test "0, nothing and a million or more are refused too" do
    assert_equal [ "請輸入大於 0 的金額" ], spend(0).tap(&:validate).errors[:amount]
    assert_equal [ "請輸入大於 0 的金額" ], spend(nil).tap(&:validate).errors[:amount]
    assert_equal [ "金額太大了" ], spend(1_000_000).tap(&:validate).errors[:amount]
    assert spend(999_999.99).valid?
  end

  test "the database refuses a negative amount even past the model" do
    spending = spend(120).tap(&:save!)
    assert_raises(ActiveRecord::StatementInvalid) { spending.update_column(:amount, -1) }
  end

  test "another person's kind can't be used" do
    SpendingKind.seed_for(users(:google_only), @home)
    theirs = @home.spending_kinds.find_by!(user: users(:google_only), name_zh: "餐飲")
    assert_not spend(120, kind: theirs).valid?
  end

  test "the starting kinds are made once, 其他 last even after a new one" do
    assert_no_difference("SpendingKind.count") { SpendingKind.seed_for(@alex, @home) }
    SpendingKind.add(@alex, @home, "寵物").save!
    names = @home.spending_kinds.where(user: @alex).ordered.map(&:name_zh)
    assert_equal %w[餐飲 交通 購物 剪髮 寵物 其他], names
    assert_equal "blue", @home.spending_kinds.find_by!(name_zh: "寵物").color
    I18n.with_locale(:en) { assert_equal "Food", @food.name }
  end

  test "deleting the person deletes their spending" do
    spend(120).save!
    sam = users(:google_only)
    SpendingKind.seed_for(sam, @home)
    @home.spendings.create!(user: sam, kind: @home.spending_kinds.find_by!(user: sam, name_zh: "交通"), spent_on: Date.new(2026, 12, 17), amount: 35)
    sam.destroy!
    assert_equal [ 0, 0 ], [ Spending.where(user_id: sam.id).count, SpendingKind.where(user_id: sam.id).count ]
    assert_equal 1, Spending.where(user: @alex).count, "others' spending stays"
  end
  test "a Note: trimmed, blank is none, up to 500 characters" do
    assert_equal "和 Amy 慶生\n信義區", spend(1, memo: "  和 Amy 慶生\n信義區 ").tap(&:validate).memo
    assert_nil spend(1, memo: "   ").tap(&:validate).memo
    assert_equal "a\nb", spend(1, memo: "a\r\nb").tap(&:validate).memo, "a line end counts once, as in the form"
    assert spend(1, memo: "字" * 500).valid?
    long = spend(1, memo: "字" * 501)
    assert_not long.valid?
    assert_equal [ "備註最多 500 個字" ], long.errors[:memo]
  end
end
