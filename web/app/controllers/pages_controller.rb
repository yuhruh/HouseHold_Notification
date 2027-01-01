# Public pages: home, privacy policy (linked from the Google OAuth consent screens) and the family
# onboarding guide and the features overview (text in the locale files), and the sitemap for search
# engines (public/robots.txt points to it).
class PagesController < ApplicationController
  include VisitTracking

  allow_unauthenticated_access
  before_action(except: :sitemap) { track_visit(action_name) }

  # Signed in: pending invitations first, then the last/first household, else onboarding (PRD §12a)
  def home
    return unless authenticated?

    if Invitation.pending_for(Current.user).exists?
      redirect_to invitations_path
    elsif household = Current.user.home_household
      redirect_to household_path(household)
    else
      redirect_to onboarding_path
    end
  end

  def privacy
  end

  def guide
  end

  def features
  end

  # The public pages, for search engines, each with its other language (?lang=)
  def sitemap
    @pages = [ root_url, features_url, guide_url, privacy_url, new_registration_url, new_session_url ]
    expires_in 1.day, public: true
  end
end
