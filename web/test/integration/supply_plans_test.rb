require "test_helper"

# Supplies › an item › Plan a purchase (Supplies::PlansController, Supplies::PlanPurchase)
class SupplyPlansTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
    Categories::Seed.call(@home)
    travel_to ActiveSupport::TimeZone[@home.time_zone].now.change(hour: 12)
    @today = @home.today
    # 2 bottles left, about 1 a day: the new ones would start in 2 days
    @supply = @home.supplies.create!(name: "Soy milk", kind: "toiletries", unit: "bottle", level: 2, guess_days_per_unit: 1)
    sign_in_as users(:alex)
  end

  teardown { travel_back }

  def plan_path(**params) = household_supply_plan_path(@home, @supply, **params)

  def get_plan(**params)
    get plan_path(**params), headers: { "Turbo-Frame" => "supply_plan" }
    assert_response :success
  end

  test "the item page has the closed row, in its own frame under the forecast" do
    get household_supply_path(@home, @supply)
    assert_select "turbo-frame#supply_plan a[data-plan-row][href=?]", plan_path, text: /購買試算\s+到期前用得完嗎？/
    assert_select "section[id=?] + turbo-frame#supply_plan", ActionView::RecordIdentifier.dom_id(@supply, :forecast)
  end

  test "12 that would leave 2: both choices, named with the number, and no Restock yet" do
    get_plan(quantity: 12, expires_on: (@today + 12).iso8601)
    assert_select "turbo-frame#supply_plan section[data-plan-card]" do
      assert_select "input#plan_quantity[value='12']"
      assert_select "input#plan_expires_on[value=?]", (@today + 12).iso8601
      assert_select "a[data-turbo-frame=supply_plan][href=?]", household_supply_path(@home, @supply), text: "關閉"
      assert_select "turbo-frame#supply_plan_result [data-plan-state=left]" do
        assert_select "[data-plan-answer]", /約 2 瓶（共 12 瓶）會在用完前過期/
        assert_select "button[name=anyway][value='1']", text: "還是買 12 瓶"
        assert_select "button[name=set_quantity][value='10']", text: "改買 10 瓶"
        assert_select "[data-plan-bar]"
        assert_select "a[data-plan-restock]", 0
      end
    end
    assert_select "button", text: /Use 10/, count: 0
  end

  test "Buy 12 anyway: kept as it is, and Restock 12 opens filled in" do
    get_plan(quantity: 12, expires_on: (@today + 12).iso8601, anyway: "1")
    assert_select "[data-plan-state=kept]" do
      assert_select "[data-plan-answer]", /買 12 瓶：約 2 瓶可能在/
      assert_select "button[data-plan-anyway]", 0
      assert_select "a[data-plan-restock][href=?]", new_household_supply_purchase_path(@home, @supply, plan: 1, quantity: 12, expires_on: (@today + 12).iso8601), text: /買好了？補貨 12 瓶/
    end
  end

  test "Buy 10 instead: all used, with Restock 10" do
    get_plan(quantity: 12, set_quantity: 10, expires_on: (@today + 12).iso8601)
    assert_select "[data-plan-state=fits]" do
      assert_select "[data-plan-answer]", /✓ 到期前 10 瓶都用得完/
      assert_select "a[data-plan-restock]", /補貨 10 瓶/
    end
  end

  test "in English" do
    users(:alex).update!(locale: "en")
    get_plan(quantity: 12, expires_on: (@today + 12).iso8601)
    assert_select "[data-plan-answer]", /~2 of 12 bottles will expire before you use them/
    assert_select "button[data-plan-anyway]", text: "Buy 12 anyway"
    assert_select "button[data-plan-instead]", text: "Buy 10 instead"
    assert_select "details summary", "How we worked it out"
  end

  test "no date yet, a date that has passed, and nonsense in the address" do
    get_plan(quantity: 12)
    assert_select "[data-plan-state=waiting] [data-plan-answer]", /什麼時候到期？/
    get_plan(quantity: 12, expires_on: (@today - 1).iso8601)
    assert_select "[data-plan-state=past]"
    get_plan(quantity: "lots", expires_on: "someday", days: "x", set_quantity: "-1")
    assert_select "input#plan_quantity[value='1']"
    assert_select "[data-plan-state=waiting]"
  end

  test "it starts at the last pack's size, and says so" do
    Supplies::LogPurchase.call(@supply, { quantity: 12, total_price: 399, store: "Costco", purchased_on: @today, left_before: 2 }, user: users(:alex))
    get_plan
    assert_select "input#plan_quantity[value='12']"
    assert_select "[data-plan-card] p", /上次買了 12 瓶（Costco，/
  end

  test "no usage rate yet: it asks how long one lasts, for this check only" do
    @supply.update!(guess_days_per_unit: nil)
    get_plan(quantity: 6, expires_on: (@today + 12).iso8601)
    assert_select "input#plan_days"
    assert_select "[data-plan-state=ask]"
    get_plan(quantity: 6, expires_on: (@today + 12).iso8601, days: 2)
    assert_select "[data-plan-state=left]"
    assert_nil @supply.reload.guess_days_per_unit
  end

  test "opened on its own, it's a page with the item's name" do
    get plan_path(quantity: 6, expires_on: (@today + 12).iso8601)
    assert_response :success
    assert_select "h1 a[href=?]", household_supply_path(@home, @supply), text: "Soy milk"
    assert_select "[data-plan-state=fits]"
  end

  test "Restock from the plan: the number and date filled in, and the plan's answer under Expires" do
    get new_household_supply_purchase_path(@home, @supply, plan: 1, quantity: 12, expires_on: (@today + 12).iso8601)
    assert_response :success
    assert_select "input[name='supply_purchase[quantity]'][value='12']"
    assert_select "input[name='supply_purchase[expires_on]'][value=?]", (@today + 12).iso8601
    assert_select "[data-plan-note]", /依照試算：這 12 瓶約有 2 瓶會在用完前過期/

    get new_household_supply_purchase_path(@home, @supply, plan: 1, quantity: "x", expires_on: "y")
    assert_response :success
    assert_select "[data-plan-note]", 0
  end

  test "a viewer, and an archived item, get no row and no plan" do
    sign_in_as users(:google_only)
    get household_supply_path(@home, @supply)
    assert_select "turbo-frame#supply_plan", 0
    get plan_path
    assert_response :forbidden

    sign_in_as users(:alex)
    @supply.update!(archived_at: Time.current)
    get household_supply_path(@home, @supply)
    assert_select "turbo-frame#supply_plan", 0
    get plan_path
    assert_response :not_found
  end
end
