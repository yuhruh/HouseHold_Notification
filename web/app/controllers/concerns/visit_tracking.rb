# The public pages (home, Features, Guide, Privacy, Sign in, Sign up, an invitation link) record a visit
# by someone not signed in: a page_visits row, and the steps of their signup_journey. Turbo frames are
# left out. No IP address is stored: with the day and the browser it makes visitor_hash, so a visitor
# counts once a day and can't be followed from one day to the next.
#   A bot (one that says so, or a made-up browser name) gets a row marked bot, once a day per page, and
#   no journey: Stats shows how many, never as visitors.
#   Every other page is given a beacon token; its visit_controller.js reports back with it as soon as it
#   opens (PageVisitsController), and again at the first scroll, tap, click or key press: only then is
#   it a person's (engaged). Scanners that run pages in a real browser load them but don't touch them. A prefetch (Turbo fetching a link on hover) gets no row: if the page is
#   then opened, its first report creates the visit and marks the journey's step.
# A failure here never breaks the page: it's reported and the page goes on.
module VisitTracking
  extend ActiveSupport::Concern

  JOURNEY_COOKIE = :journey
  # A phone app's own browser names the app, and often sends no referrer (LinkedIn's lnkd.in hides it)
  IN_APP = { "linkedin" => /LinkedInApp/i, "line" => %r{\bLine/}, "facebook" => /FBAN|FBAV|FB_IAB|FBIOS/, "instagram" => /Instagram/ }.freeze
  BOT = %r{bot|crawl|spider|slurp|preview|facebookexternalhit|embedly|whatsapp|telegram|curl|wget|python|http-?client|java/|okhttp|headless|lighthouse|pingdom|uptime|monitor}i
  # A browser name no real desktop browser sends: since Chrome 101 a computer's Chrome says
  # "Chrome/161.0.0.0" (never a full build like Chrome/134.0.6998.45) and, on a Mac, always
  # "Mac OS X 10_15_7". Scrapers pick names from old lists. Phones are left alone: in-app browsers
  # (LinkedIn, Facebook, LINE) do send full builds
  FAKE_BROWSER = %r{\((?:Macintosh|Windows NT)[^)]*\)(?!.*Mobile).*\bChrome/\d+\.0\.(?!0\.0\b)\d+\.\d+|Mac OS X (?!10_15_7\))\d+_\d+(?:_\d+)?\).*\bChrome/}

  private
    def track_visit(page, source: nil)
      return unless request.get? && request.format.html? && !turbo_frame_request? && !authenticated?

      attrs = { visited_on: Analytics::Warehouse.today, page:, source: source || visit_source, device: visit_device }
      return track_bot(attrs) if bot_request?

      attrs[:beacon_key] = SecureRandom.uuid
      @visit_beacon = PageVisit.beacon_for(attrs)
      return if prefetch_request?

      visit = PageVisit.create!(**attrs, visitor_hash:, engaged: false)
      journey = current_journey || start_journey(page, visit)
      journey.reached!(page)
    rescue ActiveRecord::ActiveRecordError => e
      Rails.error.report(e, handled: true)
    end

    # Once a day per page and bot, so one that checks every minute is still one row
    def track_bot(attrs)
      PageVisit.find_or_create_by!(**attrs.except(:source), visitor_hash:, bot: true) { it.source = attrs[:source] }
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
        first_seen_at: Time.current, engaged: false).tap do |journey|
        cookies.signed[JOURNEY_COOKIE] = { value: journey.token, expires: 90.days, httponly: true, same_site: :lax }
      end
    end

    # Turbo's hover prefetch sends X-Sec-Purpose; the browser's own Sec-Purpose or Purpose
    def prefetch_request?
      [ request.headers["Sec-Purpose"], request.headers["X-Sec-Purpose"], request.headers["Purpose"] ].compact.any? { it.include?("prefetch") }
    end

    def bot_request? = request.user_agent.blank? || request.user_agent.match?(BOT) || request.user_agent.match?(FAKE_BROWSER)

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

    def visitor_hash(day = Analytics::Warehouse.today)
      OpenSSL::HMAC.hexdigest("SHA256", Analytics::Warehouse.secret,
        [ day.iso8601, request.remote_ip, request.user_agent ].join("|"))[0, 16]
    end
end
