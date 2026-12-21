# The item page's "The open box is empty. Open a new one?" (supplies/_open_box_ask, Supplies::OpenBox):
# "Opened a new box" makes one of the boxes the open one, full (box_opened_at), with a ✓ line and Undo;
# "Not yet" (`later`) hides the question until the next count, and the morning digest reminds once
# (Supplies::Alerts). Undo (destroy) takes the opening back. The Forecast card updates in place
class Supplies::OpenBoxesController < ApplicationController
  include HouseholdScoped
  before_action :set_supply

  def create
    authorize @supply, :update?
    if params[:later].present?
      @supply.update!(box_later_at: Time.current)
      done(t("supplies.open_box.later_line"))
    else
      @supply.update!(box_opened_at: Time.current)
      box = Supplies::OpenBox.for(@supply, @supply.forecast)
      done(t("supplies.open_box.opened_line", word: helpers.unit_word(@supply.packed_in), left: helpers.unit_count(@supply.packed_in, box&.full.to_i)), undo: true)
    end
  end

  def destroy
    authorize @supply, :update?
    @supply.update!(box_opened_at: nil)
    done(t("supplies.open_box.undone"))
  end

  private

  def set_supply
    @supply = Current.household.supplies.active.includes(:purchases, :counts).find(params[:supply_id])
  end

  def done(text, undo: false)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(helpers.dom_id(@supply, :forecast), partial: "supplies/forecast",
                                                  locals: { supply: @supply, forecast: @supply.forecast, box_line: { text:, undo: } })
      end
      format.html { redirect_to household_supply_path(Current.household, @supply), notice: text, status: :see_other }
    end
  end
end
