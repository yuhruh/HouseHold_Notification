# A bill or maintenance entry (PRD §1). Status is derived; only rule 1 (paid) is stored, as
# `settled`, so "unpaid" means settled = false everywhere. Every write goes through save!.
class Record < ApplicationRecord
  MAX_AMOUNT = BigDecimal("10000000000")
  REMINDER_FREQUENCIES = %w[none daily every_3_days weekly biweekly monthly].freeze

  belongs_to :household
  belongs_to :category
  belongs_to :payment_method, optional: true
  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :import_batch, optional: true
  belongs_to :recurring_template, optional: true
  has_many_attached :photos
  has_many :reminder_logs, dependent: :delete_all
  has_many :reminder_snoozes, dependent: :delete_all

  enum :record_type, Category::RECORD_TYPES, validate: true
  enum :reminder_frequency, REMINDER_FREQUENCIES.index_by(&:itself), prefix: :reminder, validate: true
  # A field left empty in the form is stored as nil, as the sheet import does. external_ref is set
  # when the 欣桃天然氣 sync created or adopted the bill: "shintao:<用戶編號>:<限繳日>"
  normalizes :details, :payment_note, :bill_number, :external_ref, with: ->(text) { text.presence }
  normalizes :discount_kind, with: ->(text) { text.squish.presence }
  # A card discount of 0 is no discount: stored as nil, so it's never shown
  normalizes :amount_discount, with: ->(amount) { amount.zero? ? nil : amount }

  validates :title, presence: true, length: { maximum: 100 }
  validates :details, length: { maximum: 200 }
  validates :payment_note, length: { maximum: 2000 }
  validates :discount_kind, length: { maximum: 40 }
  validates :currency, inclusion: { in: Household::CURRENCIES }
  validates :amount_required, :amount_paid, :amount_discount, numericality: { greater_than_or_equal_to: 0, less_than: MAX_AMOUNT }, allow_nil: true
  validates :period_year, numericality: { only_integer: true, in: 2000..2100 }
  validates :period_start_month, :period_end_month, numericality: { only_integer: true, in: 1..12 }
  validate :period_end_year_follows_rule
  validate :belongs_to_same_household
  validate :details_for_identifier_category
  validate :amounts_consistent
  validate :payable_from_not_after_due
  validates :import_key, presence: true, on: :import
  validate :paid_on_not_in_future, on: :import

  before_validation :fill_derived_fields
  before_save { self.settled = paid_by_rule? }
  # Paying the record clears every member's snooze (PRD §6)
  after_save { reminder_snoozes.delete_all if saved_change_to_settled? && settled }
  before_create :assign_record_no
  # Auto-pay: a new bill of a kind that pays itself pays itself too (its own copy, Edit Details can change it)
  before_create { self.autopay = true if category&.autopay? && !maintenance? }

  # A bill that hasn't come in yet: no amount, no due date (Bills › Coming Up › Waiting For The Bill).
  # It isn't counted in To Pay and gets no reminders until one of the two is filled in
  scope :waiting_for_bill, -> { where(settled: false, due_on: nil, amount_required: nil).where.not(record_type: "maintenance") }

  def waiting_for_bill? = !settled && due_on.nil? && amount_required.nil? && !maintenance?

  # Billing period overlaps [from, to], both as year * 12 + month
  scope :overlapping, ->(from, to) {
    where("period_year * 12 + period_start_month <= ? AND period_end_year * 12 + period_end_month >= ?", to, from)
  }

  def period
    Period.new(start_year: period_year, start_month: period_start_month, end_year: period_end_year, end_month: period_end_month)
  end

  def period=(period)
    self.period_year, self.period_start_month, self.period_end_year, self.period_end_month = period.deconstruct
  end

  # Status rules, in order (PRD §1). `today` is the viewer's or recipient's local date. An auto-pay bill
  # past its due date is `autopay` (paying itself, waiting for the company's paid notice) until it's late
  def status(today: Date.current)
    if paid_by_rule? then :paid
    elsif autopay_waiting?(today) then :autopay
    elsif due_on && due_on < today then :overdue
    elsif paid_on && amount_paid && amount_required && amount_covered < amount_required then :partial
    else :unpaid
    end
  end

  # Auto-pay: the day after which a bill still not paid is late (usual days to the paid notice + a week)
  def autopay_late_on = due_on + category.autopay_lag_days + Category::AUTOPAY_LATE_AFTER
  # The day the company's paid notice usually comes
  def autopay_expected_on = due_on + category.autopay_lag_days

  # Past its due date, not paid and not late yet
  def autopay_waiting?(today = Date.current)
    autopay? && !settled && !maintenance? && due_on.present? && due_on < today && today <= autopay_late_on
  end

  # Still not paid a week after the paid notice usually comes
  def autopay_late?(today = Date.current)
    autopay? && !settled && !maintenance? && due_on.present? && today > autopay_late_on
  end

  # Rule 1: Expense/Tax need Paid + Discount = Required with a paid date; Maintenance needs a finished
  # date and either no Required or Paid = Required.
  def paid_by_rule?
    return false unless paid_on
    if maintenance?
      amount_required.nil? || amount_paid == amount_required
    else
      amount_required.present? && amount_paid.present? && amount_covered == amount_required
    end
  end

  # What the payment covers of the bill: Amount Paid plus the card discount (nil when nothing is paid).
  # Totals add up Amount Paid; charts that compare bills (utility trend, cycles, box plot) use this
  def amount_covered
    amount_paid && amount_paid + amount_discount.to_d
  end

  # What's still to pay: Amount Due less what's paid and the discount (nil without an amount due)
  def amount_outstanding
    amount_required && amount_required - amount_paid.to_d - amount_discount.to_d
  end

  private

  # Title defaults to the category name (titles merge per category); the end year follows the
  # year boundary rule unless it was set explicitly (the import sets it, and it's validated).
  def fill_derived_fields
    self.title = own_category.name_zh if title.blank? && own_category
    if period_year && period_start_month && period_end_month && !period_end_year_changed?
      self.period_end_year = period_end_month.to_i < period_start_month.to_i ? period_year.to_i + 1 : period_year.to_i
    end
    self.reminder_frequency = "none" if due_on.present?
    # A recurring bill's next one comes from its template (To Pay › Scheduled, then the daily job):
    # a next due date here would list it twice and offer a Done that makes an unlinked duplicate
    self.next_due_on = nil if recurring_template_id
    # Maintenance has a cost, not a bill: no card discount
    self.amount_discount = nil if maintenance?
    # A kind belongs to a discount; typed in another case it takes the spelling already used ("line points"
    # → "LINE Points"), so it adds up as one
    self.discount_kind = nil unless amount_discount
    if discount_kind && household
      self.discount_kind = household.records.where.not(id:).where("LOWER(discount_kind) = ?", discount_kind.downcase).pick(:discount_kind) || discount_kind
    end
  end

  def period_end_year_follows_rule
    return unless period_year && period_start_month && period_end_month
    expected = period_end_month < period_start_month ? period_year + 1 : period_year
    errors.add(:period_end_year, :year_boundary) unless period_end_year == expected
  end

  def belongs_to_same_household
    errors.add(:category, :invalid) if category && category.household_id != household_id
    errors.add(:category, :wrong_type) if category && record_type && category.record_type != record_type
    errors.add(:payment_method, :invalid) if payment_method && payment_method.household_id != household_id
  end

  def details_for_identifier_category
    return unless own_category&.detail_required && details.blank?
    errors.add(:details, :required_for_category, label: own_category.detail_label, category: own_category.name)
  end

  # The category when it's this household's. Another household's is only rejected
  # (belongs_to_same_household): its name and labels never reach the title or the errors.
  def own_category
    category if category&.household_id == household_id
  end

  # PRD §1 validations: a payment needs a date, Paid ≤ Required, and a paid date needs the amounts
  def amounts_consistent
    errors.add(:paid_on, :required_for_payment) if amount_paid&.positive? && paid_on.nil?
    if amount_required && amount_paid.to_d + amount_discount.to_d > amount_required
      errors.add(amount_discount ? :amount_discount : :amount_paid, amount_discount ? :discount_exceeds_required : :exceeds_required)
    end
    return unless paid_on

    errors.add(:amount_required, :required_with_paid_on) if !maintenance? && amount_required.nil?
    errors.add(:amount_paid, :required_with_paid_on) if amount_paid.nil? && (amount_required || !maintenance?)
  end

  # The payment window (Payable From → Due Date) can't end before it starts
  def payable_from_not_after_due
    errors.add(:payable_from, :after_due) if payable_from && due_on && payable_from > due_on
  end

  def paid_on_not_in_future
    today = Time.current.in_time_zone(household&.time_zone || User::DEFAULT_TIME_ZONE).to_date
    errors.add(:paid_on, :in_future) if paid_on && paid_on > today
  end

  def assign_record_no
    self.record_no ||= self.class.connection.select_value(self.class.sanitize_sql_array(
      [ "UPDATE households SET next_record_no = next_record_no + 1 WHERE id = ? RETURNING next_record_no", household_id ]
    ))
  end
end
