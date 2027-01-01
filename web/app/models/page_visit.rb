# One view of a public page by someone not signed in (VisitTracking). No IP address: visitor_hash
# counts one visitor once a day. Each page is given a beacon token (beacon_for) and reports back with
# it as soon as it opens, then again whenever it's hidden or left, with its seconds in view and the
# browser's time zone (visit_controller.js, PageVisitsController). engaged: the page was scrolled, tapped,
# clicked or typed in (false until then; nil on visits from before this was asked, counted as before). A page opened from a prefetch has no
# row until that first report, which creates it. A row that never reports back was fetched by something
# that didn't run the page (a bot), and bot rows (bot: true) come from bots that say so or fake a browser:
# Stats counts neither as a visitor. Deleted after 90 days (Analytics::Warehouse.prune); the
# fct_page_visit rows built from it stay, without anything that points to a person.
class PageVisit < ApplicationRecord
  PAGES = %w[home features guide privacy sign_in sign_up invitation].freeze
  # More than half an hour in view is a tab left open
  MAX_SECONDS = 30.minutes.to_i
  # How long after the page was given its token a report is still taken
  BEACON_FOR = 12.hours

  validates :page, inclusion: { in: PAGES }

  # The token the page reports back with: which visit it is, and enough to create it if it has no row yet
  def self.beacon_for(attrs)
    verifier.generate(attrs.slice(:beacon_key, :visited_on, :page, :source, :device).transform_values(&:to_s),
      purpose: :beacon, expires_in: BEACON_FOR)
  end

  # The visit a report is for: its row, created now if the page came from a prefetch. The day's
  # visitor_hash is worked out again from the request, so the token never carries it. nil if the token
  # is bad or too old
  def self.from_beacon(token, visitor_hash:)
    data = verifier.verified(token.to_s, purpose: :beacon)
    return unless data.is_a?(Hash) && data["beacon_key"].present? && PAGES.include?(data["page"])

    find_by(beacon_key: data["beacon_key"]) || create!(beacon_key: data["beacon_key"], visited_on: Date.parse(data["visited_on"]),
      page: data["page"], source: data["source"].presence || "direct", device: data["device"].presence || "computer", engaged: false,
      visitor_hash: visitor_hash.call(Date.parse(data["visited_on"])))
  rescue ActiveRecord::RecordNotUnique
    find_by(beacon_key: data["beacon_key"])
  rescue Date::Error
    nil
  end

  def self.verifier = Rails.application.message_verifier(:page_visit_beacon)

  # From a report: seconds only go up (0 counts: the page reported back), the zone is set once, and
  # engaged goes from false to true once (never on an older visit, whose engaged is nil)
  def record_view!(seconds:, time_zone:, engaged: false)
    seconds = Integer(seconds.to_s, exception: false)&.clamp(0, MAX_SECONDS)
    zone = self.class.time_zone(time_zone)
    changes = {}
    changes[:seconds] = seconds if seconds && (self.seconds.nil? || seconds > self.seconds)
    changes[:time_zone] = zone if zone && self.time_zone.nil?
    changes[:engaged] = true if engaged && self.engaged == false
    update_columns(changes) if changes.any?
  end

  # A real IANA zone in a country ("Europe/Madrid"), or nil: UTC says nothing, and isn't kept so a
  # later beacon with a real zone can still set it
  def self.time_zone(name)
    name = name.to_s
    name if name.present? && Analytics::Warehouse.country(name)
  end
end
