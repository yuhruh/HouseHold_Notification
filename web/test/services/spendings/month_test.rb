require "test_helper"

class Spendings::MonthTest < ActiveSupport::TestCase
  setup do
    @home = households(:home)
    @alex = users(:alex)
    SpendingKind.seed_for(@alex, @home)
    @kinds = @home.spending_kinds.where(user: @alex).index_by(&:name_zh)
    @today = Date.new(2026, 12, 17)
  end

  def spend(day, amount, kind, user: @alex)
    @home.spendings.create!(user:, kind: @home.spending_kinds.find_by!(user:, name_zh: kind), spent_on: Date.new(2026, 12, day), amount:)
  end

  def month(kind: nil) = Spendings::Month.new(@home.spendings.of(@alex), month: Date.new(2026, 12, 1), today: @today, kind:)

  test "each day's total, the month by kind, today and the change against last month" do
    spend(16, 500, "剪髮"); spend(16, 280, "餐飲"); spend(16, 35, "交通")
    spend(17, 120, "餐飲"); spend(17, 65, "餐飲")
    spend(3, 199, "購物")
    @home.spendings.create!(user: @alex, kind: @kinds["餐飲"], spent_on: Date.new(2026, 11, 20), amount: 1000)

    m = month
    assert_equal({ Date.new(2026, 12, 16) => 815, Date.new(2026, 12, 17) => 185, Date.new(2026, 12, 3) => 199 }, m.day_totals)
    assert_equal 1199, m.total
    assert_equal 185, m.today_total
    assert_equal 199, m.change
    assert_equal [ [ "剪髮", 500 ], [ "餐飲", 465 ], [ "購物", 199 ], [ "交通", 35 ] ], m.by_kind.map { [ it.first.name_zh, it.last ] }
    assert_equal %w[餐飲 交通 剪髮], m.day_kinds[Date.new(2026, 12, 16)].map(&:name_zh)
    assert m.big?(Date.new(2026, 12, 16)), "815 is more than 1.5 × the average day (400)"
    assert_not m.big?(Date.new(2026, 12, 17))
    assert_equal 31, m.days.size
  end

  test "a kind chosen: the days count only it, the bars still show every kind" do
    spend(16, 500, "剪髮"); spend(16, 280, "餐飲"); spend(17, 120, "餐飲")
    m = month(kind: @kinds["餐飲"])
    assert_equal({ Date.new(2026, 12, 16) => 280, Date.new(2026, 12, 17) => 120 }, m.day_totals)
    assert_equal [ 400, 900 ], [ m.kind_total, m.total ]
    assert_equal 2, m.by_kind.size
  end

  test "only the person's own spending counts" do
    SpendingKind.seed_for(users(:google_only), @home)
    spend(17, 120, "餐飲")
    spend(17, 9999, "餐飲", user: users(:google_only))
    assert_equal 120, month.total
  end

  test "an empty month" do
    m = month
    assert m.empty?
    assert_equal [ 0, 0, 0 ], [ m.total, m.today_total, m.change ]
    assert_empty m.by_kind
  end

  test "another month still says what today cost" do
    spend(17, 185, "餐飲")
    m = Spendings::Month.new(@home.spendings.of(@alex), month: Date.new(2026, 11, 1), today: @today)
    assert_equal [ 0, 185 ], [ m.total, m.today_total ]
  end
end
