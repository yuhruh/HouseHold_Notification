# A 中油 gas station, from 中油's open data (Vehicles::CpcOpenData): name, where it is and whether it
# has self-service pumps. Shared by every household; the station search on Log a fill-up looks here
class CpcStation < ApplicationRecord
  scope :active, -> { where(active: true) }

  # "中油 民生站": how it shows on a fill-up
  def label = "中油 #{name}"

  def self.search(text, limit: 30)
    words = text.to_s.squish.delete_prefix("中油").split
    return none if words.empty?
    words.reduce(active) { |scope, word| scope.where("name ILIKE :w OR address ILIKE :w OR city ILIKE :w OR district ILIKE :w", w: "%#{sanitize_sql_like(word)}%") }
      .order(:name).limit(limit)
  end

  # What the station sheet needs to sort by distance in the browser: compact, no addresses
  def self.compact_list
    active.where.not(lat: nil).order(:code).pluck(:code, :name, :city, :district, :lat, :lng, :self_service)
      .map { |code, name, city, district, lat, lng, self_service| [ code, name, "#{city}#{district}", lat.to_f, lng.to_f, self_service ? 1 : 0 ] }
  end
end
