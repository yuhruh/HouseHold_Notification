# The version an open app compares against its own (app-update controller), with what's new since
# the version it has. Never cached, so a deploy shows up on the next check.
class AppVersionsController < ApplicationController
  allow_unauthenticated_access only: :show

  def show
    response.headers["Cache-Control"] = "no-store"
    notes = AppVersion.since(params[:since]).map { |e| { version: e.version, date: I18n.l(e.date, format: :long), notes: e.notes } }
    body = { version: AppVersion.current, build: AppVersion.build, notes: }
    # Signed in: when Check For Updates last found a newer version on one of your devices (ms). A page
    # loaded before then updates at once instead of waiting for a quiet moment
    if authenticated? && (at = Current.user.update_everywhere_at)
      body[:everywhere_at] = (at.to_f * 1000).to_i
    end
    render json: body
  end

  # Check For Updates found a newer version on this device: your other devices follow on their next check.
  # Not for the demo account, which strangers share
  def everywhere
    Current.user.update!(update_everywhere_at: Time.current) unless Current.user.demo?
    head :no_content
  end
end
