# The reports visit_controller.js sends from a public page: as soon as it opens, then whenever it's
# hidden or left, and once at the first scroll, tap, click or key press (engaged=1). Each carries the page's beacon token (PageVisit.beacon_for, good for 12 hours), its
# seconds in view and the browser's time zone. No session and no CSRF token, because
# navigator.sendBeacon can't send one: the signed token is what lets it in, and all it can do is create
# that one visit (a page opened from a prefetch), raise its seconds, set its time zone once, and mark the
# journey as having reported back (and its step, for a prefetched page).
class PageVisitsController < ApplicationController
  include VisitTracking

  allow_unauthenticated_access
  skip_forgery_protection
  rate_limit to: 60, within: 1.minute, with: -> { head :too_many_requests }

  def create
    visit = PageVisit.from_beacon(params[:visit], visitor_hash: method(:visitor_hash))
    if visit && !visit.bot
      created = visit.previously_new_record?
      engaged = params[:engaged] == "1"
      visit.record_view!(seconds: params[:seconds], time_zone: params[:tz], engaged:)
      if (journey = current_journey)
        journey.reported!(params[:tz])
        journey.engaged! if engaged
        journey.reached!(visit.page) if created
      end
    end
    head :no_content
  rescue ActiveRecord::ActiveRecordError => e
    Rails.error.report(e, handled: true)
    head :no_content
  end
end
