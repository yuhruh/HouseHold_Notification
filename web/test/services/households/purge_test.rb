require "test_helper"

class Households::PurgeTest < ActiveSupport::TestCase
  test "no row with the household's id remains in any table that has a household_id column" do
    household = households(:home)
    Invitation.issue!(household:, invited_by: users(:alex), email: "x@example.com", role: "viewer", expires_at: nil)
    users(:google_only).update!(last_household: household)
    Categories::Seed.call(household)
    water = household.categories.find_by!(name_zh: "水費")
    household.category_aliases.create!(alias: "台電電費", category: water)
    card = household.payment_methods.create!(name: "Card", kind: "card")
    shampoo = SupplyCategory.named(household, "洗髮精")
    household.supplies.create!(name: "Lux", unit: "bottle", level: 1, category: shampoo)
    users(:google_only).supply_category_colors.create!(supply_category: shampoo, color: "moss")
    SpendingKind.seed_for(users(:alex), household)
    household.spendings.create!(user: users(:alex), kind: household.spending_kinds.first, spent_on: Date.current, amount: 120, payment_method: card)
    household.records.create!(record_type: "expense", category: water, title: "水費", payment_method: card,
      period: Period.parse(2026, "1月-2月"))

    Households::Purge.call(household, actor: users(:alex))

    conn = ActiveRecord::Base.connection
    tables = conn.tables.select { |t| conn.column_exists?(t, :household_id) } - %w[security_events]
    assert_includes tables, "memberships"
    assert_includes tables, "records"
    tables.each do |table|
      assert_equal 0, conn.select_value("SELECT COUNT(*) FROM #{conn.quote_table_name(table)} WHERE household_id = #{household.id}").to_i, table
    end
    assert_not Household.exists?(household.id)
    assert_not SupplyCategoryColor.exists?(supply_category_id: shampoo.id), "people's own colours for its categories go too"
    assert_nil users(:google_only).reload.last_household_id
    assert SecurityEvent.exists?(kind: "household_deleted", household_id: household.id)
  end
end
