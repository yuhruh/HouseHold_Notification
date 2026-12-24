# Each member's own (user): only the one who added it sees it, in Settings and every "Paid with" menu.
# On a shared bill, fill-up or account another member paid with it, others see "Alex's method" (label_for),
# never its name or last digits. `auto_assigned`: given to its owner when methods became personal (the
# member who used it most), until they say it's right or give it to someone else
class PaymentMethod < ApplicationRecord
  belongs_to :household
  belongs_to :user, optional: true
  has_many :records, dependent: :restrict_with_error
  has_many :spendings, dependent: :restrict_with_error
  has_many :fill_ups, dependent: :restrict_with_error
  has_many :recurring_templates, dependent: :restrict_with_error
  has_many :utility_accounts, dependent: :restrict_with_error
  # "Set from notes" keywords pointing at it go with it, so they're asked about again (not turned into "skip")
  has_many :payment_keywords, dependent: :delete_all

  # What can have a payment method, in the order Settings names them. One that any of these has can only be
  # archived; one never used can be deleted
  USES = %i[records spendings fill_ups recurring_templates utility_accounts].freeze

  # { method id => { records: 12, spendings: 3, ... } } for the household's methods, only the uses > 0
  # Spending is each person's own: for `viewer` it counts only theirs, and other members' spending only
  # as there being some (others_spendings), never how many
  def self.uses_by_id(household, viewer:)
    all = Hash.new { |h, k| h[k] = {} }
    USES.each do |use|
      scope = reflect_on_association(use).klass.where(household:).where.not(payment_method_id: nil)
      scope = scope.where(user: viewer) if use == :spendings
      scope.group(:payment_method_id).count.each { |id, count| all[id][use] = count }
    end
    Spending.where(household:).where.not(user: viewer).where.not(payment_method_id: nil).distinct.pluck(:payment_method_id)
      .each { all[it][:others_spendings] = 1 }
    all
  end

  def used? = USES.any? { public_send(it).exists? }

  enum :kind, { card: "card", bank: "bank", e_wallet: "e_wallet", cash: "cash", other: "other" }, validate: true

  validates :name, presence: true, length: { maximum: 40 }
  validates :last4, format: { with: /\A\d{4}\z/ }, allow_blank: true
  # Only the last 4 digits are ever kept: a name holding a full card number (13+ digits, spaces or dashes
  # between them) is refused
  CARD_NUMBER = /\d(?:[ -]?\d){12,}/
  validates :name, format: { without: CARD_NUMBER, message: :card_number }
  # Card and Bank have last digits; for the others an empty Last 4 Digits is kept empty
  KINDS_WITH_LAST4 = %w[card bank].freeze

  # "玉山 ubear ··1234", as the menus and lists show it
  def label = last4.present? ? "#{name} ··#{last4}" : name

  scope :active, -> { where(archived_at: nil) }
  scope :of, ->(user) { where(user:) }

  def mine?(viewer) = viewer.present? && user_id == viewer.id

  # What `viewer` may see of it: the label for its owner, and for everyone else whose it is and what kind
  # ("Alex's card", "Alex's bank account", "Alex's e-wallet", else "Alex's method"; "a former member's
  # method" once its owner is gone). Never its name or last digits
  OWNER_KINDS = %w[card bank e_wallet].freeze

  def label_for(viewer)
    return label if mine?(viewer)

    owner = user && household.memberships.exists?(user_id:) ? user : nil
    return I18n.t("payment_methods.former_members") unless owner

    name = owner.display_name.presence || owner.email_address.to_s.split("@").first
    OWNER_KINDS.include?(kind) ? I18n.t("payment_methods.someones_kind.#{kind}", name:) : I18n.t("payment_methods.someones", name:)
  end
end
