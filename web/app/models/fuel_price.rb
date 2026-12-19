# A fuel's list price per litre from the date it starts (中油's weekly price, from its open data:
# Vehicles::CpcOpenData). Shared by every household; a fill-up takes the price of its own day
class FuelPrice < ApplicationRecord
  validates :fuel, inclusion: { in: Vehicle::FUELS }
  validates :price, numericality: { greater_than: 0, less_than: 1000 }
  validates :effective_on, presence: true

  # The price on `date`: the latest one that had started by then, or nil
  def self.for(fuel, date) = where(fuel:, effective_on: ..date).order(effective_on: :desc).pick(:price)

  # { "95" => 32.7, … } on `date`
  def self.on(date) = Vehicle::FUELS.filter_map { |fuel| (price = self.for(fuel, date)) && [ fuel, price.to_f ] }.to_h
end
