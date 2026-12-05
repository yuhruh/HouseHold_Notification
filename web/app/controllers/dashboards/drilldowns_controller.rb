# The raw records behind a clicked chart element, from the same DashboardQuery (PRD §8), so the
# total always equals the clicked value
class Dashboards::DrilldownsController < ApplicationController
  include HouseholdScoped

  def show
    authorize Record, :show?
    @query = DashboardQuery.new(Current.household, mode: params[:mode], year: params[:year], currency: params[:currency],
      record_type: params[:record_type].presence)
    filters = params.permit(:month, :category_id, :payment_method_id).to_h.symbolize_keys.compact_blank
    @month = filters[:month]
    @box = params[:box].present?
    # A utility trend point adds up bills before card discounts (basis=bill), like the chart
    @bill = params[:basis] == "bill"
    @rows = @query.drilldown(basis: @bill ? :bill : :amount, **filters)
    @group = @box ? @query.box_groups.find { |g| g[:category].id == filters[:category_id].to_i } : nil
    @total = @rows.sum { |_, amount| amount }
  end
end
