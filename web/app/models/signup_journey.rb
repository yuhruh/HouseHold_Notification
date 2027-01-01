# One browser's way to sign up, from the first public page it opened (the "journey" cookie, 90 days):
# where it came from, and when it first saw Features, the Guide, the demo and Sign up. Anonymous until
# the person signs up; then it's theirs (user_id) and goes when the account is deleted. One that never
# signs up is deleted after 90 days (Analytics::Warehouse.prune). Steps after signing up aren't kept.
# reported_at: one of its pages reported back, so a browser ran it; without it, Stats counts it as a bot's.
# engaged: one of its pages was touched (false until then, nil on journeys from before this was asked);
# a journey that stays false is a bot's too, unless it tried the demo or signed up
class SignupJourney < ApplicationRecord
  belongs_to :user, optional: true

  # The page that counts as each step
  STEPS = { "features" => :features_at, "guide" => :guide_at, "sign_up" => :signup_view_at }.freeze

  scope :unfinished, -> { where(user_id: nil) }

  def reached!(page) = mark!(STEPS[page])

  def tried_demo! = mark!(:demo_at)

  # A page of this journey reported back (a browser ran it), with its time zone, set once
  def reported!(time_zone_name)
    changes = {}
    changes[:reported_at] = Time.current if reported_at.nil?
    zone = PageVisit.time_zone(time_zone_name)
    changes[:time_zone] = zone if zone && time_zone.nil?
    update_columns(changes) if changes.any?
  end

  def engaged! = (update_column(:engaged, true) if engaged == false)

  # The person signed up (by email or Google): the journey is theirs, and its source is their signup_source
  def signed_up!(user)
    return if user_id

    update!(user:, signed_up_at: Time.current)
    user.update_column(:signup_source, source)
  end

  private
    def mark!(column)
      update_column(column, Time.current) if column && self[column].nil? && user_id.nil?
    end
end
