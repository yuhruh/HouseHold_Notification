# 📊 Stats: how the whole app is used, from the analytics star schema (Analytics::Stats), for the
# people in ADMIN_EMAILS (User#admin?). Anyone else, signed in or not, gets the 404 page as if it
# didn't exist, and never sees the tab. Tabs: overview, features, visitors (and sign-ups), countries.
class Admin::StatsController < ApplicationController
  TABS = %w[overview features visitors countries].freeze

  allow_unauthenticated_access
  before_action :admins_only

  def show
    @tab = params[:tab].to_s.presence_in(TABS) || "overview"
    @stats = Analytics::Stats.new(params[:period], by: params[:by])
  end

  private
    def admins_only
      return if authenticated? && Current.user.admin?

      render file: Rails.public_path.join("404.html"), status: :not_found, layout: false, content_type: "text/html"
    end
end
