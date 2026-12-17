# Dashboard (PRD §8): filters year, currency, type; mode paid date / billing period; Add my spending
class DashboardsController < ApplicationController
  include HouseholdScoped
  CYCLE_VIEWS = %w[timeline yoy].freeze
  # The page's own filters, kept by the Add my spending switch and the kinds sheet's links
  KEPT_PARAMS = %w[year currency type mode utility_mode cycle_category cycle_view spending locale].freeze
  helper_method :analysis_params

  def show
    authorize Record, :show?
    @query = DashboardQuery.new(Current.household, mode: params[:mode], year: params[:year].presence || Date.current.year,
      currency: params[:currency], record_type: params[:type].presence, spending_user: (Current.user if params[:spending] == "1"))
    @utility_query = @query.with(mode: params[:utility_mode].presence_in(DashboardQuery::MODES) || "period", record_type: nil, spending_user: nil)
    @charts = DashboardCharts.new(@query, utility_query: @utility_query)
    # To Pay, Overdue and Coming Up by the Bills tabs' own rule, so the numbers match their red/sky badges
    @to_pay = Records::ToPay.new(Current.household)
    # Bills by billing cycle: one utility category (水費 first), as a timeline or year against year
    @cycle_category = @query.utility_categories.find { |c| c.id == params[:cycle_category].to_i } || @query.utility_categories.first
    @cycle_view = params[:cycle_view].presence_in(CYCLE_VIEWS) || CYCLE_VIEWS.first
    # Add my spending: the switch (?spending=1) and, on a phone, the sheet of its kinds (?kinds=1)
    @spending_on = params[:spending] == "1"
    @kinds_open = @query.spending? && params[:kinds] == "1"
  end

  private

  def analysis_params = request.query_parameters.slice(*KEPT_PARAMS).select { |_, v| v.is_a?(String) }.symbolize_keys
end
