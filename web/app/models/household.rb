class Household < ApplicationRecord
  CURRENCIES = %w[TWD USD].freeze
  # Currencies without cents: amounts are typed as whole numbers
  WHOLE_CURRENCIES = %w[TWD].freeze
  # What the supply category colours look like (Settings › Categories › Supplies): muted or brighter
  SUPPLY_PALETTES = %w[earthy clear].freeze

  has_many :memberships, dependent: :destroy
  has_many :users, through: :memberships
  has_many :invitations, dependent: :destroy
  # Deleted only by Households::Purge, in order
  has_many :categories
  has_many :category_aliases
  has_many :payment_methods
  has_many :payment_keywords
  has_many :records
  has_many :biller_codes
  has_many :record_events
  has_many :import_batches
  has_many :import_keys
  has_many :import_previews
  has_many :recurring_templates
  has_many :reminder_deliveries
  has_many :supplies
  has_many :supply_categories
  has_many :supply_purchases
  has_many :supply_prices
  has_many :supply_barcodes
  has_many :receipt_imports
  has_many :receipt_sellers
  has_many :receipt_item_matches
  has_one :drive_backup
  has_one :gas_account
  has_one :electricity_account
  has_one :water_account
  has_one :forwarding_inbox
  has_one :owner_membership, -> { where(role: "owner") }, class_name: "Membership"
  has_one :owner, through: :owner_membership, source: :user

  validates :name, presence: true, length: { maximum: 60 }
  validates :default_currency, inclusion: { in: CURRENCIES }
  validates :reminder_lead_days, numericality: { only_integer: true, in: 0..30 }
  validates :supply_palette, inclusion: { in: SUPPLY_PALETTES }

  # Recurring generation runs in the owner's zone (PRD §11)
  def time_zone = owner&.time_zone || User::DEFAULT_TIME_ZONE

  # Today in the owner's zone (supply forecasts and alerts)
  def today = Time.current.in_time_zone(ActiveSupport::TimeZone[time_zone] || Time.zone).to_date
end
