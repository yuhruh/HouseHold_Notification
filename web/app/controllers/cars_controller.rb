# Car (maintenance and mileage): under construction. For now the page is a preview, with sample numbers,
# of what it will hold; nothing is saved yet
class CarsController < ApplicationController
  include HouseholdScoped

  def show
    authorize Current.household, :show?
  end
end
