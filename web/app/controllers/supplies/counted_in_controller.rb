# Edit item › Counted in: switch an item between packs and boxes, and pieces (Supplies::CountBy).
# #new asks first, with each product's packs and pieces; #create turns the history over
class Supplies::CountedInController < ApplicationController
  include HouseholdScoped
  before_action :set_supply

  def new
    @count_by = Supplies::CountBy.new(@supply)
    @to = @count_by.direction
    redirect_to edit_household_supply_path(Current.household, @supply), status: :see_other unless @to
  end

  def create
    to = params[:to].to_s.presence_in(%w[pieces packs])&.to_sym
    Supplies::CountBy.call(@supply, to:)
    # Back to packs on purpose: the item page doesn't ask about pieces again
    @supply.update_columns(pieces_declined_at: Time.current) if to == :packs
    redirect_to household_supply_path(Current.household, @supply), notice: t(".#{to}", item: @supply.name), status: :see_other
  rescue ArgumentError
    redirect_to edit_household_supply_path(Current.household, @supply), alert: t(".refused"), status: :see_other
  end

  private

  def set_supply
    @supply = Current.household.supplies.active.includes(:purchases, :counts, :prices).find(params[:supply_id])
    authorize @supply, :update?
  end
end
