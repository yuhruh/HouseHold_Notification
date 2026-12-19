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

  ASK_AGAIN_AFTER = 10.minutes
  RECENT = 8.days # 中油 lists this week's price (and next week's): an older day can't be asked for

  # Log a fill-up with no price stored for its day (a new deploy, a night the job failed): ask 中油 now,
  # briefly, at most once every 10 minutes for the whole app. :stored, :fetched, :failed (中油 didn't
  # answer, or was asked a moment ago with no luck) or :too_old. 中油's stations follow in the background
  # when there are none yet
  def self.ensure_for(date, fetcher: nil)
    FetchCpcStationsJob.perform_later if !CpcStation.exists? && Rails.cache.write("cpc/stations_asked", true, expires_in: 1.hour, unless_exist: true)
    return :stored if where(effective_on: ..date).exists?
    return :too_old if date < Date.current - RECENT
    return :failed unless Rails.cache.write("cpc/prices_asked", true, expires_in: ASK_AGAIN_AFTER, unless_exist: true)
    fetcher ||= Vehicles::CpcOpenData.fetcher || ->(url) { Vehicles::CpcOpenData.fetch(url, open_timeout: 3, read_timeout: 5) }
    Vehicles::CpcOpenData.new(fetcher:).prices
    where(effective_on: ..date).exists? ? :fetched : :failed
  end
end
