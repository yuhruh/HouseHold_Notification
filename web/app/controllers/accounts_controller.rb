# My Account (PRD §13): profile, email, password, sign-in methods, sessions, households, danger zone
class AccountsController < ApplicationController
  def show
    @user = Current.user
  end

  def update
    @user = Current.user
    # Other visitors share the demo account and see its name
    if @user.demo? && params[:user]&.key?(:display_name) && params[:user][:display_name].to_s.squish != @user.display_name.to_s
      return redirect_to(account_path, alert: t("demo.not_available"), status: :see_other)
    end
    if @user.update(params.expect(user: %i[display_name locale time_zone reminder_hour push_show_amounts]).tap { |p| p[:locale] = p[:locale].presence })
      redirect_to account_path, notice: t(".saved")
    else
      render :show, status: :unprocessable_content
    end
  end
end
