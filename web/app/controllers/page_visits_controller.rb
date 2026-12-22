# The beacon visit_controller.js sends when a public page is hidden or left: its seconds in view and the
# browser's time zone, for the visit the page was given (a signed id, good for 2 hours). No session and
# no CSRF token, because navigator.sendBeacon can't send one: the signed id is what lets it in, and all
# it can do is raise that one visit's seconds and set its time zone (and the journey's) once.
class PageVisitsController < ApplicationController
  include VisitTracking

  allow_unauthenticated_access
  skip_forgery_protection
  rate_limit to: 60, within: 1.minute, with: -> { head :too_many_requests }

  def create
    if (visit = PageVisit.find_signed(params[:visit].to_s, purpose: :beacon))
      visit.record_view!(seconds: params[:seconds], time_zone: params[:tz])
      current_journey&.note_time_zone(params[:tz])
    end
    head :no_content
  end
end
