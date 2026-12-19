# Each week: 中油's station list, for the station search on Log a fill-up
class FetchCpcStationsJob < ApplicationJob
  queue_as :default

  def perform = Vehicles::CpcOpenData.new.stations
end
