# My Account (PRD §13): the overview of its sections, and each section on its own page (profile, theme,
# email, password, sign-in methods, signed-in devices, ledgers, notifications, push devices); the danger
# zone is Account::DeletionsController
class AccountsController < ApplicationController
  SECTIONS = %w[profile theme email password sign_in sessions ledgers notifications devices].freeze

  def show
  end

  def section
    @section = params[:section]
    @user = Current.user
  end

  def update
    @user = Current.user
    @section = SECTIONS.include?(params[:section]) ? params[:section] : "profile"
    # Other visitors share the demo account and see its name
    if @user.demo? && params[:user]&.key?(:display_name) && params[:user][:display_name].to_s.squish != @user.display_name.to_s
      return redirect_to(account_section_path(@section), alert: t("demo.not_available"), status: :see_other)
    end
    if @user.update(params.expect(user: %i[display_name locale time_zone reminder_hour push_show_amounts]).tap { |p| p[:locale] = p[:locale].presence })
      redirect_to account_section_path(@section), notice: t(".saved")
    else
      render :section, status: :unprocessable_content
    end
  end
end
