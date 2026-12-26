# Your supply category colours, Earthy or Clear (My Account › Theme, and the switch in Settings ›
# Categories › Supplies): only what you see, in every household you're in. Goes back to the page it came from
class SupplyPalettesController < ApplicationController
  def update
    palette = params[:palette].presence_in(User::SUPPLY_PALETTES)
    Current.user.update!(supply_palette: palette) if palette
    redirect_back_or_to account_section_path(:theme)
  end
end
