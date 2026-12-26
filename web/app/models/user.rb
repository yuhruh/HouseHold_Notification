class User < ApplicationRecord
  DEFAULT_TIME_ZONE = "Asia/Taipei".freeze
  UNCONFIRMED_TTL = 7.days
  EMAIL_MAX = 254
  DISPLAY_NAME_MAX = 60
  # What supply category colours look like to this person, in every household: muted or brighter
  SUPPLY_PALETTES = %w[earthy clear].freeze
  # First-time tips (TipsHelper#page_tips), each shown by itself once: New (add a bill here), the New
  # sheet's Bill / Supply, −1 on Supplies, Record Payment on an unpaid bill, Analysis's total
  TIPS = %w[new new_sheet used_one record_payment analysis].freeze

  # Google-only users have no password, so presence isn't validated
  has_secure_password validations: false
  has_one_attached :avatar
  has_many :sessions, dependent: :destroy
  has_many :identities, dependent: :destroy
  has_many :memberships, dependent: :destroy
  has_many :households, through: :memberships
  has_many :reauth_codes, dependent: :delete_all
  has_many :notification_preferences, dependent: :delete_all
  has_many :reminder_deliveries, dependent: :destroy
  has_many :notifications, dependent: :delete_all
  has_many :push_subscriptions, dependent: :delete_all
  has_many :supply_favorites, dependent: :delete_all
  has_many :supply_category_colors, dependent: :delete_all
  # Spending is private: it goes with the person (spendings before their kinds)
  has_many :spendings, dependent: :delete_all
  has_many :spending_kinds, dependent: :delete_all
  has_many :spending_imports, dependent: :delete_all
  # How they came to sign up (VisitTracking); goes with the account
  has_one :signup_journey, dependent: :delete
  has_many :sent_invitations, class_name: "Invitation", foreign_key: :invited_by_id, inverse_of: :invited_by, dependent: :nullify
  belongs_to :last_household, class_name: "Household", optional: true

  normalizes :email_address, :unconfirmed_email, with: ->(e) { e.strip.downcase }
  # One line of plain text: other members see it, and it's written into emails the app sends
  normalizes :display_name, with: ->(name) { name.gsub(/[[:cntrl:]]/, " ").squish }

  # Each is checked when it changes, so an account from before these rules can still be saved.
  # An address is exactly one address: mail goes to it as written, and "a@x.com, b@y.com" would
  # reach everyone on the list.
  validates :email_address, format: { with: URI::MailTo::EMAIL_REGEXP }, length: { maximum: EMAIL_MAX },
    allow_nil: true, if: :will_save_change_to_email_address?
  validates :unconfirmed_email, format: { with: URI::MailTo::EMAIL_REGEXP }, length: { maximum: EMAIL_MAX },
    allow_nil: true, if: :will_save_change_to_unconfirmed_email?
  validates :display_name, length: { maximum: DISPLAY_NAME_MAX }, if: :will_save_change_to_display_name?
  validates :password, length: { in: 8..72 }, confirmation: true, allow_nil: true
  validates :time_zone, inclusion: { in: ->(_) { TZInfo::Timezone.all_identifiers } }
  validates :supply_palette, inclusion: { in: SUPPLY_PALETTES }
  validates :locale, inclusion: { in: ->(_) { I18n.available_locales.map(&:to_s) } }, allow_nil: true

  # The token embeds the pending address, so changing it invalidates older links
  generates_token_for :email_confirmation, expires_in: 24.hours do
    unconfirmed_email
  end

  scope :stale_unconfirmed, -> { where(email_address: nil, created_at: ...UNCONFIRMED_TTL.ago).where.missing(:identities) }

  # The 📊 Stats page (Admin::StatsController) is theirs: the addresses in the ADMIN_EMAILS variable
  # (commas between), set on the server only. Never the demo account; none when it isn't set
  def admin?
    email_address.present? && !demo && self.class.admin_emails.include?(email_address.downcase)
  end

  def self.admin_emails = ENV.fetch("ADMIN_EMAILS", "").split(",").map { it.strip.downcase }.reject(&:empty?)

  def self.valid_time_zone(name)
    TZInfo::Timezone.all_identifiers.include?(name) ? name : DEFAULT_TIME_ZONE
  end

  # Moves the pending address into email_address. False if someone verified it first.
  def confirm_email!
    update!(email_address: unconfirmed_email, unconfirmed_email: nil, email_confirmed_at: Time.current)
    true
  rescue ActiveRecord::RecordNotUnique
    reload
    false
  end

  def password_set? = password_digest.present?

  # A Google-only user has no digest, so Rails' check would answer at once. Hash the attempt anyway,
  # as authenticate_by does for an unknown address, so sign-in timing doesn't tell which addresses
  # belong to Google-only accounts (PRD §10).
  def authenticate_password(unencrypted_password)
    return super if password_set?

    self.class.new(password: unencrypted_password)
    false
  end

  def google_identity = identities.find_by(provider: "google_oauth2")

  # Sign-in methods left if Google were disconnected (PRD §10: never remove the last one)
  def can_disconnect_google? = password_set? && email_address.present?

  # GET / lands here: last household if still a member, else the first one (PRD §12a)
  def home_household
    (last_household if last_household_id && memberships.exists?(household_id: last_household_id)) ||
      households.order("memberships.created_at").first
  end

  # Ledger settings menu groups (household_settings/_layout) a member can fold
  SETTINGS_GROUPS = %w[ledger bills accounts data you security alerts].freeze

  def settings_folded?(group) = settings_folded.include?(group)

  # Folded or opened in SQL, so two devices changing different groups at once both keep their change
  def fold_settings_group!(group, folded)
    return unless SETTINGS_GROUPS.include?(group)
    sql = folded ? "array_append(array_remove(settings_folded, ?), ?)" : "array_remove(settings_folded, ?)"
    self.class.where(id:).update_all([ "settings_folded = #{sql}", *[ group ] * (folded ? 2 : 1) ])
    self.settings_folded = folded ? (settings_folded - [ group ]) + [ group ] : settings_folded - [ group ]
  end

  # Ledger home starter cards (Dashboard::Overview) a member can turn off
  DASHBOARD_PARTS = %w[spending supplies vehicles].freeze

  def dashboard_hidden?(part) = dashboard_hidden.include?(part)

  # Hidden or shown again in SQL, like fold_settings_group!; "all" shows every one again
  def hide_dashboard_part!(part, hidden)
    if part == "all" && !hidden
      self.class.where(id:).update_all(dashboard_hidden: [])
      return self.dashboard_hidden = []
    end
    return unless DASHBOARD_PARTS.include?(part)
    sql = hidden ? "array_append(array_remove(dashboard_hidden, ?), ?)" : "array_remove(dashboard_hidden, ?)"
    self.class.where(id:).update_all([ "dashboard_hidden = #{sql}", *[ part ] * (hidden ? 2 : 1) ])
    self.dashboard_hidden = hidden ? (dashboard_hidden - [ part ]) + [ part ] : dashboard_hidden - [ part ]
  end

  def seen_tip?(key) = seen_tips.include?(key)

  # Appended in SQL, so two tips closed at once on two devices both stay seen
  def see_tip!(key)
    return if seen_tip?(key)
    self.class.where(id:).where.not("? = ANY(seen_tips)", key).update_all([ "seen_tips = array_append(seen_tips, ?)", key ])
    seen_tips << key
  end

  # To Pay › ✓ Paid Automatically: a bill closed with ✕ Got It. Appended in SQL, keeping the last
  # AUTOPAY_SEEN_KEPT (a bill is only shown for two days)
  AUTOPAY_SEEN_KEPT = 50

  def see_autopaid!(record_id)
    record_id = record_id.to_i
    return if autopay_seen.include?(record_id)
    self.class.where(id:).where.not("? = ANY(autopay_seen)", record_id)
      .update_all([ "autopay_seen = (array_append(autopay_seen, ?::bigint))[greatest(1, cardinality(autopay_seen) + 2 - ?):]", record_id, AUTOPAY_SEEN_KEPT ])
    self.autopay_seen = (autopay_seen + [ record_id ]).last(AUTOPAY_SEEN_KEPT)
  end
end
