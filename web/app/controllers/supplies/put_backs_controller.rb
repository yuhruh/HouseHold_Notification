# Put back: an archived item back on the list, with its history, prices, barcodes and usage, from
# wherever it turned up: its row in the archived list or in a search, its page, Restock's "Archived"
# section, a scan of its barcode. With `restock`, the Restock form opens next (with the scanned
# barcode, if any); otherwise its page, with a ✓ line and Undo (archives it again)
class Supplies::PutBacksController < ApplicationController
  include HouseholdScoped

  def create
    supply = Current.household.supplies.find(params[:supply_id])
    authorize supply, :archive?
    supply.update!(archived_at: nil, kept_at: nil)
    if params[:restock] == "1"
      scan = { barcode: params[:barcode].presence, product_name: params[:product_name].presence }.compact
      redirect_to new_household_supply_purchase_path(Current.household, supply, back: 1, **scan), status: :see_other
    else
      flash[:put_back] = supply.id
      redirect_to household_supply_path(Current.household, supply), status: :see_other
    end
  end
end
