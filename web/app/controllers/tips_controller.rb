# A tip was shown (Got it, Next, or tapped past): remembered on the account so it doesn't show by itself
# again, on this or any other device. The ? in the header still shows it
class TipsController < ApplicationController
  def update
    Current.user.see_tip!(params[:id]) if User::TIPS.include?(params[:id])
    head :no_content
  end
end
