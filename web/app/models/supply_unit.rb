# A household's own unit ("tablet" / "tablets"), added from Edit item's unit lists (＋ New unit…).
# Everyone in the household gets it in those lists from then on; other households never see it.
# Items, purchases and old prices name it by `key` ("u12") where a built-in unit has its word
# ("piece"). In Chinese one word does for both (`other` = `one`). Supplies::Units looks up the words.
class SupplyUnit < ApplicationRecord
  KEY = /\Au(\d+)\z/

  belongs_to :household
  belongs_to :created_by, class_name: "User", optional: true

  normalizes :one, :other, with: ->(word) { word.to_s.squish.presence }

  before_validation { self.other ||= one }

  validates :one, :other, presence: true, length: { maximum: 20 }
  validates :one, uniqueness: { scope: :household_id, case_sensitive: false }

  scope :ordered, -> { order(:id) }

  def key = "u#{id}"

  def self.id_of(key) = key.to_s[KEY, 1]&.to_i
end
