# To Pay › ✓ Paid Automatically: ✕ Got It closes an auto-paid bill's green card for this member (on
# every device), then back to To Pay
class AutopaidController < ApplicationController
  include HouseholdScoped

  def update
    record = Current.household.records.find(params[:id])
    authorize record, :show?
    Current.user.see_autopaid!(record.id)
    redirect_to household_pending_path(Current.household), status: :see_other
  end
end
