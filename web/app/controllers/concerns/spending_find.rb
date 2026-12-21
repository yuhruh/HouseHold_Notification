# Spending › Find's words and filters, read from the request: for the results (spendings#index ?find=1)
# and for Download these (spendings/exports, the same params). Only ever the person's own spending, and
# only kinds and payment methods they have used
module SpendingFind
  extend ActiveSupport::Concern

  private
    def own_spendings = Current.household.spendings.of(Current.user)

    def find_search
      @find_kinds = Current.household.spending_kinds.where(user: Current.user).where(id: own_spendings.select(:spending_kind_id)).ordered.to_a
      @find_methods = Current.household.payment_methods.where(id: own_spendings.select(:payment_method_id)).includes(:user).order(:name).to_a
      filters = Spendings::Search::Filters.new(
        year: params[:in_year].to_s.then { it.to_i if it.match?(/\A\d{4}\z/) },
        month: params[:in_month].to_s.then { it.to_i if it.match?(/\A\d{1,2}\z/) && it.to_i.between?(1, 12) },
        kind_id: @find_kinds.find { it.id.to_s == params[:kind_id].to_s }&.id,
        payment_method_id: @find_methods.find { it.id.to_s == params[:paid_with].to_s }&.id,
        min: find_amount(:min), max: find_amount(:max))
      Spendings::Search.new(own_spendings, q: params[:q].to_s.first(100), filters:, shown: params[:shown] || Spendings::Search::PER_PAGE)
    end

    # The Find params as they came, for links that keep them (Download these)
    def find_params = params.permit(:q, :in_year, :in_month, :kind_id, :paid_with, :min, :max).to_h.compact_blank

    def find_amount(key)
      value = params[key].to_s.delete(",").strip
      BigDecimal(value) if value.match?(/\A\d{1,7}(\.\d{1,2})?\z/)
    end
end
