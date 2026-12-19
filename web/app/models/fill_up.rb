# One fill-up at the pump. Typed: the odometer, litres and price per litre, and a discount either per
# litre (NT$1 off each litre with a card) or on the total (a NT$10 coupon). Worked out on save: the
# pump total and what was paid (pump total − discount), unless the receipt's own total was typed over
# it (paid_edited). A top-up (not filled to full) gets no km/L of its own: its litres count in the next
# full tank (Vehicles::Tanks). The form asks only what was paid and the odometer: the price per litre
# comes from 中油's list price (FuelPrice) or what was typed at that station before, the discount from
# the last fill-up there, and the litres are worked out from them (work_out_from_paid, here too so the
# form works without JavaScript); type the litres instead and the price is worked out. Where: the
# station's name, its brand, and the 中油 station's code when it's one (CpcStation).
class FillUp < ApplicationRecord
  DISCOUNT_MODES = %w[per_litre total].freeze
  MAX_AMOUNT = 1_000_000
  BRANDS = %w[cpc formosa national fu_mao taiya shanlong beiji uni_president taisugar other].freeze
  # 中油's list price, typed (or worked out from typed litres), read off the e-invoice, or imported
  PRICE_SOURCES = %w[list typed scanned imported].freeze
  # What 中油 self-service takes off a litre, for a self-service station not used before
  SELF_SERVICE_OFF = { "diesel" => 1.2 }.tap { it.default = 0.8 }.freeze

  belongs_to :household
  belongs_to :vehicle
  belongs_to :payment_method, optional: true
  belongs_to :filled_by, class_name: "User", optional: true
  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :fill_up_import, optional: true # brought in from another app's backup

  normalizes :discount_kind, with: ->(text) { text.to_s.squish.presence }
  normalizes :station, with: ->(text) { text.to_s.squish.presence }
  normalizes :brand, :cpc_station_code, with: ->(text) { text.to_s.strip.presence }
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
  validates :brand, inclusion: { in: BRANDS }, allow_nil: true
  validates :price_source, inclusion: { in: PRICE_SOURCES }
  validates :invoice_no, uniqueness: { scope: :household_id }, allow_nil: true
  validate :discount_within_total, :same_household

  before_validation :set_currency, :work_out_from_paid, :work_out_paid, :match_discount_kind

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

  # How a station's discount is remembered: by its name, case and spaces ignored
  def self.station_key(station) = station.to_s.squish.downcase

  private

  def round(amount) = Supplies::Currency.round(amount, currency.presence || "TWD")

  def set_currency
    self.currency = household&.default_currency || "TWD" if new_record? || currency.blank?
  end

  # What was paid typed: the litres from the price and discount (paid = litres × (price − off per
  # litre) − off the total), or the price from typed litres. 2 decimals; what was paid is kept as typed
  def work_out_from_paid
    return unless paid_edited && paid&.positive?
    per_litre = discount_mode == "per_litre" ? discount_value.to_d : 0
    on_total = discount_mode == "total" ? discount_value.to_d : 0
    if litres.blank? && unit_price && unit_price > per_litre
      self.litres = ((paid + on_total) / (unit_price - per_litre)).round(2)
    elsif unit_price.blank? && litres&.positive?
      self.unit_price = ((paid + on_total) / litres + per_litre).round(2)
    end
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
