# "⇄ Make 'Used 1 box' the button" (and back) at the end of the Used ⌄ menu, for an item counted in
# pieces and bought in boxes of one size: which one the main button takes (Supply#used_takes_pack),
# for everyone in the household. Nothing else changes: the count, history and forecast stay in pieces.
# The Forecast card updates in place with a ✓ line and Undo (the swap back).
# count=pieces: an item counted in boxes of one size (Supplies::CountBy#one_box) counts what's inside
# too, the same switch as Edit item › Counted in, with "Used 1 box" staying the button; its Undo
# (count=packs) switches it back to boxes
class Supplies::UsedButtonsController < ApplicationController
  include HouseholdScoped

  def create
    @supply = Current.household.supplies.active.includes(:purchases, :counts).find(params[:supply_id])
    authorize @supply, :update?
    line = params[:count].present? ? count_inside : swap
    return head(:unprocessable_content) unless line

    text = line[:text]
    respond_to do |format|
      # The item page's Forecast card, or the list's row and card, whichever was tapped
      format.turbo_stream do
        forecast = @supply.forecast
        back = line.slice(:swap_back, :count_back).compact.to_h { |key, value| [ key == :swap_back ? :takes : :count, value ] }.presence
        list_line = { text:, back: }
        render turbo_stream: [
          turbo_stream.replace(helpers.dom_id(@supply, :forecast), partial: "supplies/forecast", locals: { supply: @supply, forecast:, box_line: line }),
          turbo_stream.replace(helpers.dom_id(@supply, :row), partial: "supplies/row", locals: { supply: @supply, forecast:, menu_state: nil, line: list_line }),
          turbo_stream.replace(helpers.dom_id(@supply, :card), partial: "supplies/card", locals: { supply: @supply, forecast:, menu_state: nil, line: list_line })
        ]
      end
      format.html { redirect_to household_supply_path(Current.household, @supply), notice: text, status: :see_other }
    end
  end

  private

  def swap
    return unless @supply.box_size

    @supply.update!(used_takes_pack: params[:takes] == "pack")
    { text: t("supplies.open_box.swapped", button: helpers.supply_used_one(@supply)), swap_back: @supply.used_takes_pack ? "piece" : "pack" }
  end

  def count_inside
    count_by = Supplies::CountBy.new(@supply)
    if params[:count] == "pieces"
      return unless count_by.one_box

      Supply.transaction do
        Supplies::CountBy.call(@supply, to: :pieces)
        @supply.update!(used_takes_pack: true)
      end
      @supply.reload
      box = Supplies::OpenBox.for(@supply, @supply.forecast)
      { text: t("supplies.open_box.counting_inside", left: helpers.supply_box_left(box), all: helpers.supply_count(@supply, box.left)), count_back: "packs" }
    else
      return unless count_by.direction == :packs

      Supply.transaction do
        Supplies::CountBy.call(@supply, to: :packs)
        @supply.update!(used_takes_pack: false)
      end
      @supply.reload
      { text: t("supplies.open_box.counting_boxes", left: helpers.supply_count(@supply, @supply.forecast.on_hand_rounded)) }
    end
  end
end
