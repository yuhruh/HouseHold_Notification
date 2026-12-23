# The public pages (home, Features, Guide, Privacy, Sign in, Sign up, an invitation link) record a visit
# by someone not signed in: a page_visits row, and the steps of their signup_journey. Bots, link
# previews, Turbo frames and prefetches are left out. No IP address is stored: with the day and the
# browser it makes visitor_hash, so a visitor counts once a day and can't be followed from one day to
# the next. The page's visit_controller.js sends back the seconds in view and the browser's time zone
# (PageVisitsController). A failure here never breaks the page: it's reported and the page goes on.
module VisitTracking
  extend ActiveSupport::Concern

  JOURNEY_COOKIE = :journey
  # A phone app's own browser names the app, and often sends no referrer (LinkedIn's lnkd.in hides it)
  IN_APP = { "linkedin" => /LinkedInApp/i, "line" => %r{\bLine/}, "facebook" => /FBAN|FBAV|FB_IAB|FBIOS/, "instagram" => /Instagram/ }.freeze
  BOT = %r{bot|crawl|spider|slurp|preview|facebookexternalhit|embedly|whatsapp|telegram|curl|wget|python|http-?client|java/|okhttp|headless|lighthouse|pingdom|uptime|monitor}i

  private
    def track_visit(page, source: nil)
      return unless trackable_visit?

      @page_visit = PageVisit.create!(visited_on: Analytics::Warehouse.today, page:, source: source || visit_source,
        device: visit_device, visitor_hash:)
      journey = current_journey || start_journey(page, @page_visit)
      journey.reached!(page)
    rescue ActiveRecord::ActiveRecordError => e
      Rails.error.report(e, handled: true)
    end

    def current_journey
      token = cookies.signed[JOURNEY_COOKIE]
      SignupJourney.find_by(token:) if token.present?
    end

    # The person just signed up: their journey's source becomes users.signup_source
    def finish_journey(user)
      current_journey&.signed_up!(user)
    rescue ActiveRecord::ActiveRecordError => e
      Rails.error.report(e, handled: true)
    end

    def start_journey(page, visit)
      SignupJourney.create!(token: SecureRandom.base58(24), source: visit.source, landing: page, device: visit.device,
        first_seen_at: Time.current).tap do |journey|
        cookies.signed[JOURNEY_COOKIE] = { value: journey.token, expires: 90.days, httponly: true, same_site: :lax }
      end
    end

    def trackable_visit?
      request.get? && request.format.html? && !turbo_frame_request? && !prefetch_request? && !bot_request? && !authenticated?
    end

    # Turbo's hover prefetch sends X-Sec-Purpose; the browser's own Sec-Purpose or Purpose
    def prefetch_request?
      [ request.headers["Sec-Purpose"], request.headers["X-Sec-Purpose"], request.headers["Purpose"] ].compact.any? { it.include?("prefetch") }
    end

    def bot_request? = request.user_agent.blank? || request.user_agent.match?(BOT)

    # ?utm_source= first, then the site the link was on, then the app whose own browser it is, else
    # "direct". Moving between this site's own pages is "internal". Stats groups a site's names into one
    # place (lnkd.in, linkedin.com and the LinkedIn app are all LinkedIn: Analytics::Warehouse.place)
    def visit_source
      utm = params[:utm_source].to_s.downcase.gsub(/[^a-z0-9._-]/, "").first(40)
      return utm if utm.present?

      host = (URI.parse(request.referer.to_s).host rescue nil).to_s.downcase.delete_prefix("www.")
      return "internal" if host.present? && host == request.host.to_s.downcase.delete_prefix("www.")
      return host.first(100) if host.present?

      IN_APP.find { |_, agent| request.user_agent.to_s.match?(agent) }&.first || "direct"
    end

    def visit_device
      agent = request.user_agent.to_s
      if agent.match?(/iPad|Tablet/i) then "tablet"
      elsif agent.match?(/Mobi|Android|iPhone/i) then "phone"
      else "computer"
      end
    end

    def visitor_hash
      OpenSSL::HMAC.hexdigest("SHA256", Analytics::Warehouse.secret,
        [ Analytics::Warehouse.today.iso8601, request.remote_ip, request.user_agent ].join("|"))[0, 16]
    end
end
