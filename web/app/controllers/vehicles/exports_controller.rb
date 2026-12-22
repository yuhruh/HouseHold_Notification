# Vehicles › Export…: the CSV of the vehicles, dates and parts picked in the sheet (vehicles/export).
# Without JavaScript, or opened on its own, the same choices as a page. Every member can export, like
# Bills' export; nothing is changed
class Vehicles::ExportsController < ApplicationController
  include HouseholdScoped

  def show
    authorize Vehicle, :index?
    chosen = Current.household.vehicles.find_by(id: params[:vehicle]) if params[:vehicle].present?
    @choice = Vehicles::ExportChoice.new(Current.household, params.permit(:dates, vehicles: [], what: []), chosen:)
    respond_to do |format|
      format.html
      format.csv do
        count_feature("vehicles.export")
        export = @choice.export
        send_data export.to_csv, type: "text/csv; charset=utf-8", filename: export.filename
      end
    end
  end
end
