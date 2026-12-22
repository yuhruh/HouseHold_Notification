# One browser's way to sign up, from the first public page it opened (the "journey" cookie, 90 days):
# where it came from, and when it first saw Features, the Guide, the demo and Sign up. Anonymous until
# the person signs up; then it's theirs (user_id) and goes when the account is deleted. One that never
# signs up is deleted after 90 days (Analytics::Warehouse.prune). Steps after signing up aren't kept.
class SignupJourney < ApplicationRecord
  belongs_to :user, optional: true

  # The page that counts as each step
  STEPS = { "features" => :features_at, "guide" => :guide_at, "sign_up" => :signup_view_at }.freeze

  scope :unfinished, -> { where(user_id: nil) }

  def reached!(page) = mark!(STEPS[page])

  def tried_demo! = mark!(:demo_at)

  def note_time_zone(name)
    zone = PageVisit.time_zone(name)
    update_column(:time_zone, zone) if zone && time_zone.nil?
  end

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
