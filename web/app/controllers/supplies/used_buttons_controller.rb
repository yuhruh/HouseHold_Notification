# "⇄ Make 'Used 1 box' the button" (and back) at the end of the Used ⌄ menu, for an item counted in
# pieces and bought in boxes of one size: which one the main button takes (Supply#used_takes_pack),
# for everyone in the household. Nothing else changes: the count, history and forecast stay in pieces.
# The Forecast card updates in place with a ✓ line and Undo (the swap back)
class Supplies::UsedButtonsController < ApplicationController
  include HouseholdScoped

  def create
    @supply = Current.household.supplies.active.includes(:purchases, :counts).find(params[:supply_id])
    authorize @supply, :update?
    return head(:unprocessable_content) unless @supply.box_size

    @supply.update!(used_takes_pack: params[:takes] == "pack")
    text = t("supplies.open_box.swapped", button: helpers.supply_used_one(@supply))
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(helpers.dom_id(@supply, :forecast), partial: "supplies/forecast",
                                                  locals: { supply: @supply, forecast: @supply.forecast, box_line: { text:, swap_back: @supply.used_takes_pack ? "piece" : "pack" } })
      end
      format.html { redirect_to household_supply_path(Current.household, @supply), notice: text, status: :see_other }
    end
  end
end
