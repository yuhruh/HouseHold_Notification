# A car or scooter the household keeps fill-ups for (the Vehicles tab). What the app calls it:
# the nickname when it has one; else, when the household has another vehicle of the same kind, its
# model; else just "Car" or "Scooter". Two active vehicles may not end up with the same name.
class Vehicle < ApplicationRecord
  KINDS = { car: "car", scooter: "scooter" }.freeze
  FUELS = %w[92 95 98 diesel].freeze
  # A car's shape, only for its picture (icons/hatchback.png, sedan, suv, pickup_truck, rv); nil is a hatchback, as every
  # car was before there was a choice. Scooters have none
  BODY_STYLES = %w[hatchback sedan suv pickup_truck rv].freeze
  # The paint, as on the Add/Edit swatches: [name, swatch hex]. Each has its picture under icons/vehicles/
  # (hatchback_red.png, sedan_red.png, scooter_red.png); no color is the black car or yellow scooter
  COLORS = { "white" => "#ffffff", "black" => "#1f2937", "silver" => "#c7cbd1", "gray" => "#6b7280", "red" => "#dc2626",
             "blue" => "#2563eb", "green" => "#16a34a", "yellow" => "#facc15", "orange" => "#f97316", "brown" => "#8b5e3c" }.freeze
  # Common brands offered as you type (any name is accepted)
  BRANDS = %w[Toyota Honda Nissan Mitsubishi Mazda Ford Hyundai Kia Lexus Suzuki Subaru Volkswagen BMW Mercedes-Benz Audi Volvo
              Luxgen Tesla Kymco SYM Yamaha Suzuki PGO Aeon Vespa].uniq.freeze
  MAX_ODOMETER = 10_000_000

  belongs_to :household
  has_many :fill_ups, dependent: :destroy
  belongs_to :fill_up_import, optional: true # added by an import (Undo takes it away)

  enum :kind, KINDS, validate: true

  normalizes :brand, :model, :nickname, with: ->(text) { text.to_s.squish.presence }
  normalizes :color, with: ->(text) { text.to_s.strip.downcase.presence }
  normalizes :plate, with: ->(text) { text.to_s.squish.upcase.presence }
  normalizes :body_style, with: ->(text) { text.to_s.strip.downcase.presence }
  before_validation { self.body_style = nil if scooter? }

  validates :fuel, inclusion: { in: FUELS }
  validates :color, inclusion: { in: COLORS.keys }, allow_nil: true
  validates :body_style, inclusion: { in: BODY_STYLES }, allow_nil: true
  validates :brand, length: { maximum: 40 }
  validates :model, length: { maximum: 60 }
  validates :nickname, length: { maximum: 30 }
  validates :plate, length: { maximum: 12 }
  validates :year, numericality: { only_integer: true, greater_than_or_equal_to: 1950, less_than_or_equal_to: ->(_) { Date.current.year + 1 } }, allow_nil: true
  validates :tank_litres, numericality: { greater_than: 0, less_than: 1000 }, allow_nil: true
  validates :start_odometer, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than: MAX_ODOMETER }
  validate :name_tells_it_apart

  scope :active, -> { where(archived_at: nil) }
  scope :ordered, -> { order(:position, :id) }

  # Names for several vehicles at once (the picker, the lists), without a query each
  def self.name_all(vehicles)
    active = vehicles.first&.household&.vehicles&.active.to_a || []
    vehicles.each { it.display_name = it.name_among(active) }
    vehicles
  end

  attr_writer :display_name

  def display_name = @display_name ||= name_among(household.vehicles.active.to_a)

  # Its name when `others` are the household's active vehicles (itself included or not)
  def name_among(others)
    return nickname if nickname
    same_kind = archived_at || others.any? { it.kind == kind && it.id != id }
    (model if same_kind) || kind_label
  end

  def kind_label = I18n.t("vehicles.kinds.#{kind}")

  # "2019 Toyota Corolla Altis · ABC-1234": what tells two similar vehicles apart
  def description = [ [ year, brand, model ].compact.join(" ").presence, plate ].compact.join(" · ")

  # The latest reading: the last fill-up's odometer, or the one given when the vehicle was added
  def odometer = [ start_odometer, fill_ups.maximum(:odometer) || 0 ].max

  def archived? = archived_at.present?

  private

  # Two active vehicles shown under one name can't be told apart: ask for a nickname
  def name_tells_it_apart
    return if archived_at || household.nil?
    others = household.vehicles.active.where.not(id:).to_a
    everyone = others + [ self ]
    mine = name_among(everyone)
    return unless others.any? { it.name_among(everyone) == mine }
    errors.add(:nickname, :same_name, name: mine)
  end
end
