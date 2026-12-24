# One view of a public page by someone not signed in (VisitTracking). No IP address: visitor_hash
# counts one visitor once a day. The page sends back its seconds in view and the browser's time zone
# when it's left (PageVisitsController). Deleted after 90 days (Analytics::Warehouse.prune); the
# fct_page_visit rows built from it stay, without anything that points to a person.
class PageVisit < ApplicationRecord
  PAGES = %w[home features guide privacy sign_in sign_up invitation].freeze
  # More than half an hour in view is a tab left open
  MAX_SECONDS = 30.minutes.to_i

  validates :page, inclusion: { in: PAGES }

  # From the beacon: seconds only go up (it's sent each time the page is hidden), the zone is set once
  def record_view!(seconds:, time_zone:)
    seconds = Integer(seconds.to_s, exception: false)&.clamp(0, MAX_SECONDS)
    zone = self.class.time_zone(time_zone)
    changes = {}
    changes[:seconds] = seconds if seconds && seconds > self.seconds.to_i
    changes[:time_zone] = zone if zone && self.time_zone.nil?
    update_columns(changes) if changes.any?
  end

  # A real IANA zone in a country ("Europe/Madrid"), or nil: UTC says nothing, and isn't kept so a
  # later beacon with a real zone can still set it
  def self.time_zone(name)
    name = name.to_s
    name if name.present? && Analytics::Warehouse.country(name)
  end
end
