namespace :cpc do
  desc "Fetch 中油's list prices and station list now (the jobs do it each night / week)"
  task fetch: :environment do
    data = Vehicles::CpcOpenData.new
    puts "Prices: #{data.prices.inspect}, stations: #{data.stations.inspect}"
  end
end
