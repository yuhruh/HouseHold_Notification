require "test_helper"

class Vehicles::CpcOpenDataTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  setup do
    @prices = file_fixture("cpc/prices.json").read
    @stations = file_fixture("cpc/stations.json").read
  end

  def data(responses) = Vehicles::CpcOpenData.new(fetcher: ->(url) { responses[url] })

  test "ROC dates" do
    assert_equal Date.new(2026, 12, 14), Vehicles::CpcOpenData.roc_date("1151214")
    assert_equal Date.new(2010, 1, 4), Vehicles::CpcOpenData.roc_date("990104")
    assert_nil Vehicles::CpcOpenData.roc_date("1151399")
    assert_nil Vehicles::CpcOpenData.roc_date("")
  end

  test "prices: the four fuels by the day they start, next week's kept for its day; fetched again, nothing doubles" do
    assert_equal 5, data(Vehicles::CpcOpenData::PRICES_URL => @prices).prices
    assert_equal({ "92" => 31.2, "95" => 32.7, "98" => 34.7, "diesel" => 29.9 }, FuelPrice.on(Date.new(2026, 12, 19)))
    assert_equal 33.1, FuelPrice.for("95", Date.new(2026, 12, 21)).to_f
    assert_nil FuelPrice.for("95", Date.new(2026, 12, 13))
    assert_no_difference -> { FuelPrice.count } do
      data(Vehicles::CpcOpenData::PRICES_URL => @prices).prices
    end
  end

  test "stations: fishing-boat stations left out, self-service and fuels kept; gone from the list, inactive" do
    old = CpcStation.create!(code: "X1", name: "舊站")
    assert_equal 3, data(Vehicles::CpcOpenData::STATIONS_URL => @stations).stations
    assert_nil CpcStation.find_by(code: "D2030")
    badu = CpcStation.find_by!(code: "D2041")
    assert_equal [ "八堵站", "基隆市", "暖暖區", true, %w[92 95 98 diesel] ], [ badu.name, badu.city, badu.district, badu.self_service, badu.fuels ]
    assert_in_delta 25.104, badu.lat.to_f, 0.001
    assert_not CpcStation.find_by!(code: "KK6212A01").self_service
    assert_not old.reload.active
    assert_equal %w[D2041], CpcStation.search("中油 八堵").pluck(:code)
  end

  test "a failed fetch or a broken answer keeps what's stored" do
    FuelPrice.create!(fuel: "95", price: 32.0, effective_on: Date.new(2026, 12, 1))
    CpcStation.create!(code: "D1", name: "民生站")
    assert_nil data({}).prices
    assert_nil data(Vehicles::CpcOpenData::STATIONS_URL => "<html>busy</html>").stations
    assert_equal 32.0, FuelPrice.for("95", Date.new(2026, 12, 19)).to_f
    assert CpcStation.find_by!(code: "D1").active
  end

  test "the jobs fetch; the nightly one fetches stations too while there are none" do
    calls = []
    Vehicles::CpcOpenData.stub_fetcher(->(url) { calls << url && nil }) do
      FetchFuelPricesJob.perform_now
      FetchCpcStationsJob.perform_now
      assert_equal [ Vehicles::CpcOpenData::PRICES_URL, Vehicles::CpcOpenData::STATIONS_URL, Vehicles::CpcOpenData::STATIONS_URL ], calls

      CpcStation.create!(code: "D1", name: "民生站")
      calls.clear
      FetchFuelPricesJob.perform_now
      assert_equal [ Vehicles::CpcOpenData::PRICES_URL ], calls
    end
  end

  test "no price for the day: 中油 is asked right then, at most once every 10 minutes; an old day isn't asked" do
    # The day after the fixture's Dec 19, so that day is still recent enough to ask about
    travel_to Time.zone.local(2026, 12, 20, 12)
    calls = 0
    answer = ->(url) { calls += 1; url == Vehicles::CpcOpenData::PRICES_URL ? @prices : nil }
    with_memory_cache do
      assert_equal :too_old, FuelPrice.ensure_for(Date.current - 30, fetcher: answer)
      assert_equal :failed, FuelPrice.ensure_for(Date.new(2026, 12, 19), fetcher: ->(_url) { calls += 1; nil })
      assert_equal :failed, FuelPrice.ensure_for(Date.new(2026, 12, 19), fetcher: answer) # asked a moment ago
      assert_equal 1, calls
      travel FuelPrice::ASK_AGAIN_AFTER + 1.second do
        assert_equal :fetched, FuelPrice.ensure_for(Date.new(2026, 12, 19), fetcher: answer)
      end
      assert_equal :stored, FuelPrice.ensure_for(Date.new(2026, 12, 19), fetcher: answer)
      assert_equal 2, calls
    end
  end

  test "no 中油 stations yet: their fetch is queued, once an hour" do
    with_memory_cache do
      assert_enqueued_jobs 1, only: FetchCpcStationsJob do
        FuelPrice.ensure_for(Date.current, fetcher: ->(_url) { nil })
        FuelPrice.ensure_for(Date.current, fetcher: ->(_url) { nil })
      end
    end
  end

  private

  def with_memory_cache
    before = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    yield
  ensure
    Rails.cache = before
  end
end
