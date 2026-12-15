# The item page's question about counting in pieces (supplies/_pieces_ask), answered "Keep 17 packs +
# 1 box": not asked again for this item (Supply#asks_for_pieces?). Edit item › Counted in still switches
class Supplies::KeepPacksController < ApplicationController
  include HouseholdScoped

  def create
    supply = Current.household.supplies.active.find(params[:supply_id])
    authorize supply, :update?
    supply.update_columns(pieces_declined_at: Time.current)
    redirect_to household_supply_path(Current.household, supply), status: :see_other
  end
end
