# Ledger settings › Auto-pay: which kinds of bill (categories) pay themselves, and from which card.
# Turning one on or off changes that kind's unpaid bills too; paid bills keep what they were.
# Everyone sees it; owners and co-owners change it (as Categories)
class AutopaysController < ApplicationController
  include HouseholdScoped

  def index
    authorize Category, :index?
    @rows = Autopay::Overview.new(Current.household).rows
  end

  def update
    category = Current.household.categories.where(record_type: %w[expense tax]).find(params[:id])
    authorize category
    permitted = own_payment_method(params.expect(category: %i[autopay payment_method_id]), category.autopay_payment_method_id)
    Category.transaction do
      on = permitted[:autopay] == "1"
      card = permitted[:payment_method_id].presence || (default_card(category) if on && !category.autopay?)
      category.update!(autopay: on, autopay_payment_method_id: card)
      category.records.where(settled: false).where.not(record_type: "maintenance").update_all(autopay: category.autopay)
    end
    redirect_to household_autopays_path(Current.household, anchor: "autopay-#{category.id}"),
      notice: t(category.autopay ? ".on" : ".off", name: category.name)
  end

  private

  # Turned on with no card picked: the card its gas / electricity / water account uses, else the one its
  # latest bill was paid with
  def default_card(category)
    category.utility_accounts.enabled.where.not(payment_method_id: nil).pick(:payment_method_id) ||
      category.records.where.not(payment_method_id: nil).order(Arel.sql("paid_on DESC NULLS LAST"), id: :desc).pick(:payment_method_id)
  end
end
