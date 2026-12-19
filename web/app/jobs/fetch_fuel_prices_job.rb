# Each night: 中油's list prices (they change on Monday 00:00 and are listed by Sunday); the station
# list too while there's none yet (a new deploy), so the station search works the next morning
class FetchFuelPricesJob < ApplicationJob
  queue_as :default

  def perform
    data = Vehicles::CpcOpenData.new
    data.prices
    data.stations unless CpcStation.exists?
  end
end
