class PaymentMethod < ApplicationRecord
  belongs_to :household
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
  def self.uses_by_id(household)
    USES.each_with_object(Hash.new { |h, k| h[k] = {} }) do |use, all|
      reflect_on_association(use).klass.where(household:).where.not(payment_method_id: nil).group(:payment_method_id).count
        .each { |id, count| all[id][use] = count }
    end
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
end
