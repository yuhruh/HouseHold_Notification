# A Ledger settings menu group folded or opened: remembered on the account, so the menu opens the same
# way next time, on this or any other device
class SettingsGroupsController < ApplicationController
  def update
    Current.user.fold_settings_group!(params[:id], params[:folded] == "1")
    head :no_content
  end
end
