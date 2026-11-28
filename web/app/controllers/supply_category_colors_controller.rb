# Supplies › a category › Your colour: anyone in the household, viewers too, gives a supply category
# their own colour, which only they see, or goes back to the category's own ("same")
class SupplyCategoryColorsController < ApplicationController
  include HouseholdScoped
  before_action :set_category

  def edit
    authorize @category, :own_color?
  end

  def update
    authorize @category, :own_color?
    mine = Current.user.supply_category_colors.find_or_initialize_by(supply_category: @category)
    if params[:color] == "same"
      mine.destroy! if mine.persisted?
    elsif (color = params[:color].presence_in(SupplyCategory::COLORS))
      mine.update!(color:)
    else
      @invalid = true
      return render :edit, status: :unprocessable_content
    end
    redirect_to household_categories_path(Current.household, anchor: "supplies"), notice: t(".saved")
  end

  private

  def set_category
    @category = Current.household.supply_categories.find(params[:supply_category_id])
  end
end
