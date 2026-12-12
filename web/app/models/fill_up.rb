# One fill-up at the pump. Typed: the odometer, litres and price per litre, and a discount either per
# litre (NT$1 off each litre with a card) or on the total (a NT$10 coupon). Worked out on save: the
# pump total and what was paid (pump total − discount), unless the receipt's own total was typed over
# it (paid_edited). A top-up (not filled to full) gets no km/L of its own: its litres count in the next
# full tank (Vehicles::Tanks).
class FillUp < ApplicationRecord
  DISCOUNT_MODES = %w[per_litre total].freeze
  MAX_AMOUNT = 1_000_000

  belongs_to :household
  belongs_to :vehicle
  belongs_to :payment_method, optional: true
  belongs_to :filled_by, class_name: "User", optional: true
  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :fill_up_import, optional: true # brought in from another app's backup

  normalizes :discount_kind, with: ->(text) { text.to_s.squish.presence }
  normalizes :station, with: ->(text) { text.to_s.squish.presence }
  normalizes :invoice_no, with: ->(text) { text.to_s.strip.upcase.presence }
  # No discount is stored as none, so it's never shown
  normalizes :discount_value, with: ->(amount) { amount.zero? ? nil : amount }

  validates :filled_on, presence: true
  validates :fuel, inclusion: { in: Vehicle::FUELS }
  validates :discount_mode, inclusion: { in: DISCOUNT_MODES }
  validates :odometer, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than: Vehicle::MAX_ODOMETER }
  validates :litres, numericality: { greater_than: 0, less_than: 1000 }
  validates :unit_price, numericality: { greater_than_or_equal_to: 0, less_than: 1000 }
  validates :discount_value, numericality: { greater_than_or_equal_to: 0, less_than: MAX_AMOUNT }, allow_nil: true
  validates :paid, numericality: { greater_than_or_equal_to: 0, less_than: MAX_AMOUNT }
  validates :discount_kind, length: { maximum: 40 }
  validates :station, length: { maximum: 60 }
  validates :invoice_no, uniqueness: { scope: :household_id }, allow_nil: true
  validate :discount_within_total, :same_household

  before_validation :set_currency, :work_out_paid, :match_discount_kind

  # Oldest first, the way prices and tanks are compared
  scope :chronological, -> { order(:filled_on, :odometer, :id) }

  def pump_total = litres && unit_price ? round(litres * unit_price) : nil

  # What the discount takes off, in money
  def discount_amount
    return 0 if discount_value.nil? || litres.nil?
    round(discount_mode == "per_litre" ? discount_value * litres : discount_value)
  end

  # What the discount (or a typed-over total) really took off the pump total
  def saved = [ (pump_total || 0) - (paid || 0), 0 ].max

  # Your real price per litre, after the discount
  def paid_per_litre = paid && litres&.positive? ? paid / litres : nil

  def discount_per_litre = litres&.positive? ? saved / litres : 0

  def top_up? = !full_tank

  private

  def round(amount) = Supplies::Currency.round(amount, currency.presence || "TWD")

  def set_currency
    self.currency = household&.default_currency || "TWD" if new_record? || currency.blank?
  end

  def work_out_paid
    self.discount_kind = nil unless discount_value
    return if paid_edited && paid
    self.paid_edited = false
    self.paid = pump_total ? [ pump_total - discount_amount, 0 ].max : nil
  end

  # A kind typed in another case takes the spelling already used ("line points" → "LINE Points"),
  # like a bill's card discount
  def match_discount_kind
    return unless discount_kind && household
    self.discount_kind = household.fill_ups.where.not(id:).where("LOWER(discount_kind) = ?", discount_kind.downcase).pick(:discount_kind) || discount_kind
  end

  def discount_within_total
    return unless discount_value && pump_total && !paid_edited
    errors.add(:discount_value, :more_than_total) if discount_amount > pump_total
  end

  def same_household
    errors.add(:vehicle, :invalid) if vehicle && vehicle.household_id != household_id
    errors.add(:payment_method, :invalid) if payment_method && payment_method.household_id != household_id
  end
end
