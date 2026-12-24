# Per-household categories, seeded per type (PRD §3). detail_required is true only for the
# seeded 牌照稅 and 保險 and isn't editable in v1.
class Category < ApplicationRecord
  RECORD_TYPES = { expense: "expense", maintenance: "maintenance", tax: "tax" }.freeze

  belongs_to :household
  has_many :records, dependent: :restrict_with_error
  has_many :category_aliases, dependent: :destroy
  has_many :biller_codes, dependent: :delete_all
  has_many :utility_accounts, dependent: :restrict_with_error
  # Auto-pay (Ledger settings › Auto-pay): bills of this kind pay themselves, from this card
  belongs_to :autopay_payment_method, class_name: "PaymentMethod", optional: true

  enum :record_type, RECORD_TYPES, validate: true

  validates :name_zh, presence: true, length: { maximum: 40 }, uniqueness: { scope: %i[household_id record_type] }
  validates :name_en, length: { maximum: 40 }
  validate :autopay_payment_method_of_this_ledger

  scope :active, -> { where(archived_at: nil) }
  scope :ordered, -> { order(:record_type, :position, :id) }

  def name = I18n.locale == :en ? name_en.presence || name_zh : name_zh
  def detail_label = I18n.locale == :en ? detail_label_en.presence || detail_label_zh : detail_label_zh

  # Auto-pay: how many days after the due date the company's paid notice usually comes, from this kind's
  # last paid bills (the middle one, at least 3, at most 30); 14 with none. Late is a week after that
  AUTOPAY_DEFAULT_LAG = 14
  AUTOPAY_LATE_AFTER = 7

  def autopay_lag_days
    @autopay_lag_days ||= begin
      gaps = records.where(settled: true).where.not(due_on: nil).where.not(paid_on: nil)
        .order(due_on: :desc).limit(6).pluck(:due_on, :paid_on).map { |due, paid| [ (paid - due).to_i, 0 ].max }.sort
      gaps.empty? ? AUTOPAY_DEFAULT_LAG : gaps[gaps.size / 2].clamp(3, 30)
    end
  end

  # A company tells the app when it's paid (a gas, electricity or water account is on for this kind): the
  # bill waits for that. Without one, an auto-pay bill is marked paid on its due date (Autopay::Settle)
  def paid_notice? = defined?(@paid_notice) ? @paid_notice : (@paid_notice = utility_accounts.where(enabled: true).exists?)

  # Who sends the paid notice (the sync: "gas", "taipower", "water", from the account that's on), or nil
  NOTICE_FROM = { "GasAccount" => "gas", "ElectricityAccount" => "taipower", "WaterAccount" => "water" }.freeze
  def paid_notice_from = NOTICE_FROM[utility_accounts.where(enabled: true).pick(:type)]

  private

  def autopay_payment_method_of_this_ledger
    errors.add(:autopay_payment_method, :invalid) if autopay_payment_method && autopay_payment_method.household_id != household_id
  end
end
