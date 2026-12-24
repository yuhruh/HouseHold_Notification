require "test_helper"

# Ledger home: under Bills, a card for each of Spending, Supplies and Vehicles in use, a dashed starter
# card for each not used yet, which a member can turn off (kept on the account) and bring back
class DashboardCardsTest < ActionDispatch::IntegrationTest
  include VehicleTestHelper

  setup do
    @home = households(:home)
    @alex = users(:alex)
    @alex.update!(locale: "en")
  end

  test "nothing used yet: three starter cards, each with a ✕, and no Show hidden link" do
    sign_in_as @alex
    get household_path(@home)
    assert_select "[data-testid=dashboard-cards] li", 3
    assert_select "[data-testid=starter-spending] a[href=?]", new_household_spending_path(@home), text: /Add first spending/
    assert_select "[data-testid=starter-supplies] a[href=?]", new_household_supply_path(@home)
    assert_select "[data-testid=starter-vehicles] a[href=?]", new_household_vehicle_path(@home)
    assert_select "[data-testid=dashboard-cards] button[data-action='dashboard-cards#hide']", 3
    assert_select "[data-testid=dashboard-cards] ul.md\\:grid-cols-3, ul.md\\:grid-cols-3[data-testid=dashboard-cards]"
    assert_select "[data-testid=show-hidden]", 0
  end

  test "parts in use show their numbers; spending is only your own" do
    travel_to Time.zone.local(2026, 12, 20, 12) do
      SpendingKind.seed_for(@alex, @home)
      food = @home.spending_kinds.find_by!(user: @alex, name_zh: "餐飲")
      @home.spendings.create!(user: @alex, kind: food, spent_on: Date.new(2026, 12, 3), amount: 900)
      @home.spendings.create!(user: @alex, kind: food, spent_on: Date.new(2026, 11, 3), amount: 1000)
      paper = @home.supplies.create!(name: "Toilet paper", kind: "toiletries", unit: "roll", level: 0, guess_days_per_unit: 3)
      paper.purchases.create!(household: @home, purchased_on: Date.new(2026, 12, 1), quantity: 1, total_price: 10, left_before: 0)
      car = make_vehicle(@home, brand: "Toyota")
      fill(car, "2026-11-20", 41_400, 30, 30)
      fill(car, "2026-12-12", 41_800, 32, 30)

      sign_in_as @alex
      get household_path(@home)
      assert_select "[data-testid=card-spending][href=?]", household_spendings_path(@home), text: /Spending · Dec.*NT\$900.*-10% vs Nov/m
      assert_select "[data-testid=card-supplies][href=?]", household_supplies_path(@home), text: /1 to buy.*Toilet paper/m
      assert_select "[data-testid=card-vehicles][href=?]", household_vehicles_path(@home), text: /12\.5 km\/L.*Last fill-up/m
      assert_select "[data-testid^=starter-]", 0
      assert_select "ul.md\\:grid-cols-3[data-testid=dashboard-cards]"

      sam = users(:google_only)
      sam.update!(locale: "en")
      sign_in_as sam
      get household_path(@home)
      assert_select "[data-testid=card-spending]", 0, "Alex's spending isn't Sam's"
      assert_select "[data-testid=starter-spending]", 1, "a viewer can still track their own spending"
      assert_select "[data-testid=card-supplies]"
    end
  end

  test "a viewer gets no supplies or vehicles starters" do
    sign_in_as users(:google_only)
    get household_path(@home)
    assert_select "[data-testid=starter-spending]"
    assert_select "[data-testid=starter-supplies]", 0
    assert_select "[data-testid=starter-vehicles]", 0
    assert_select "ul.md\\:grid-cols-1[data-testid=dashboard-cards]"
  end

  test "✕ hides a starter for that member only; Show hidden cards brings them back; using it shows its card" do
    sign_in_as @alex
    patch dashboard_card_path("vehicles", hidden: 1)
    assert_response :no_content
    patch dashboard_card_path("supplies", hidden: 1)
    patch dashboard_card_path("nonsense", hidden: 1)
    assert_equal %w[vehicles supplies], @alex.reload.dashboard_hidden

    get household_path(@home)
    assert_select "[data-testid=starter-vehicles]", 0
    assert_select "[data-testid=starter-supplies]", 0
    assert_select "ul.md\\:grid-cols-1[data-testid=dashboard-cards]"
    assert_select "[data-testid=show-hidden]", value: "Show hidden cards (2)"

    make_vehicle(@home, brand: "Toyota")
    get household_path(@home)
    assert_select "[data-testid=card-vehicles]", 1, "in use: its real card, though the starter was hidden"
    assert_select "[data-testid=show-hidden]", value: "Show hidden card (1)"

    patch dashboard_card_path("supplies", hidden: 0)
    assert_equal %w[vehicles], @alex.reload.dashboard_hidden, "Undo"
    patch dashboard_card_path("all", hidden: 0, return_to: @home.id)
    assert_redirected_to household_path(@home)
    assert_equal [], @alex.reload.dashboard_hidden
    assert_equal [], users(:google_only).reload.dashboard_hidden
  end
end
