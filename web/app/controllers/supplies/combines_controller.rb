# Edit › Combine another item into this one: the item being edited ("Shampoo") is kept, and another
# item, saved for one product ("Promise Volume Shampoo"), moves into it and becomes a brand of it
# (Supplies::Combine). #new asks which item, the ones in the same category first; each choice asks
# to confirm, since it can't be undone. When the two count differently (packs of 4 and boxes of 40,
# or one in pieces: Supplies::CombineUnits), #new with `from` asks how to count them together.
class Supplies::CombinesController < ApplicationController
  include HouseholdScoped
  before_action :set_supply

  def new
    if params[:from]
      @other = others.find(params[:from])
      @units = Supplies::CombineUnits.new(@other, @supply)
      return render :units if @units.ask?
    end
    @same, @others = others.includes(:category, :purchases, :prices).order(:name).partition { it.supply_category_id == @supply.supply_category_id }
    @asks = (@same + @others).select { Supplies::CombineUnits.new(it, @supply).ask? }.map(&:id)
  end

  def create
    other = others.find(params[:from])
    units = Supplies::CombineUnits.new(other, @supply)
    if units.ask?
      to = params[:count_in].to_s.presence_in(%w[pieces packs])&.to_sym
      return redirect_to new_household_supply_combine_path(Current.household, @supply, from: other.id), status: :see_other unless to
      units.call(to:, sizes:, user: Current.user)
    else
      Supplies::Combine.call(other, into: @supply, user: Current.user)
    end
    redirect_to household_supply_path(Current.household, @supply), notice: t(".combined", item: other.name, target: @supply.name), status: :see_other
  rescue ArgumentError
    redirect_to new_household_supply_combine_path(Current.household, @supply, from: other.id), alert: t(".sizes_needed"), status: :see_other
  end

  private

  def set_supply
    @supply = Current.household.supplies.find(params[:supply_id])
    authorize @supply, :combine?
  end

  # Any other item still in use, whatever its unit: the count keeps the unit of the item kept, unless
  # Supplies::CombineUnits asks
  def others = Current.household.supplies.active.where.not(id: @supply.id)

  # The sizes typed for products with none: { supply id => { product key => "40" } }, sent by index
  # (a product's name can hold any character): keys[12][0] = "Ciao 560g", sizes[12][0] = "40"
  def sizes
    keys = params.fetch(:keys, {}).to_unsafe_h
    typed = params.fetch(:sizes, {}).to_unsafe_h
    keys.to_h { |id, names| [ id.to_s, names.to_h { |index, key| [ key.to_s, typed.dig(id, index).to_s.strip ] } ] }
  end
end
