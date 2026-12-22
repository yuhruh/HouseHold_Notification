# Plan a purchase, on the item page: how many you'd buy and the date on the pack, and whether
# they'd all be used before then (Supplies::PlanPurchase). Nothing is saved: it's a GET, and Restock
# (Supplies::PurchasesController#new with plan=1) is where the purchase is recorded.
#
# The item page's "supply_plan" frame loads this in place of the closed row; the card's form
# reloads only its "supply_plan_result" frame as you type, so the fields keep their focus.
class Supplies::PlansController < ApplicationController
  include HouseholdScoped

  def show
    @supply = Current.household.supplies.active.includes(:purchases, :counts).find(params[:supply_id])
    authorize @supply, :update?
    count_feature("supplies.plan", once_a_day: true)
    @forecast = @supply.forecast
    @last = @supply.latest_purchase
    @plan = Supplies::PlanPurchase.new(@supply, forecast: @forecast, **Supplies::PlanPurchase.inputs(params, quantity: @last&.quantity))
  end
end
