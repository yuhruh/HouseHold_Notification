# A ledger home starter card turned off (✕) or on again (Undo, Show hidden cards): remembered on the
# account, so the ledger home shows the same cards on any device. Undo answers with nothing (the page
# already shows it); Show hidden cards goes back to the ledger home
class DashboardCardsController < ApplicationController
  def update
    Current.user.hide_dashboard_part!(params[:id], params[:hidden] == "1")
    if params[:return_to].present? && (household = Current.user.households.find_by(id: params[:return_to]))
      redirect_to household_path(household)
    else
      head :no_content
    end
  end
end
