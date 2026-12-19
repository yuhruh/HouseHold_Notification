require "net/http"

module Vehicles
  # 中油's open data (no key needed): its weekly list price per fuel, and its station list. Prices
  # are kept by the date they start (牌價生效日期, ROC calendar: 1151214 = 2026-12-14), so next week's
  # price, often listed a day early, waits for its day. Stations missing from the list are marked
  # inactive; fishing-boat stations are left out. A failed fetch keeps what's stored. Only the request
  # leaves the app, with a generic User-Agent.
  class CpcOpenData
    PRICES_URL = "https://vipmbr.cpc.com.tw/opendata/mainprodlistprice"
    STATIONS_URL = "https://vipmbr.cpc.com.tw/opendata/getstationinfo"
    USER_AGENT = "HouseholdTracker/1.0"
    FUELS = { "92無鉛汽油" => "92", "95無鉛汽油" => "95", "98無鉛汽油" => "98", "超級柴油" => "diesel" }.freeze
    STATION_FUELS = { "無鉛92" => "92", "無鉛95" => "95", "無鉛98" => "98", "超柴" => "diesel" }.freeze

    # ->(url) { body string, or nil on any failure }: used when none is passed in; the test suite sets
    # one that never reaches 中油
    class_attribute :fetcher, default: nil

    # In tests: another fetcher for the block
    def self.stub_fetcher(fetcher)
      before = self.fetcher
      self.fetcher = fetcher
      yield
    ensure
      self.fetcher = before
    end

    def initialize(fetcher: nil) = @fetcher = fetcher || self.class.fetcher || self.class.method(:fetch)

    def self.fetch(url, redirects: 3, open_timeout: 5, read_timeout: 30)
      uri = URI(url)
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout:, read_timeout:) do |http|
        http.get(uri.request_uri, "User-Agent" => USER_AGENT, "Accept" => "application/json")
      end
      return fetch(URI.join(url, response["location"]).to_s, redirects: redirects - 1, open_timeout:, read_timeout:) if response.is_a?(Net::HTTPRedirection) && redirects.positive?
      response.is_a?(Net::HTTPSuccess) ? response.body.force_encoding("UTF-8") : nil
    rescue StandardError => e
      Rails.logger.warn("[cpc] #{url}: #{e.class}: #{e.message}")
      nil
    end

    # "1151214" → 2026-12-14
    def self.roc_date(text)
      digits = text.to_s.strip
      return unless digits.match?(/\A\d{6,7}\z/)
      Date.new(digits[0..-5].to_i + 1911, digits[-4..-3].to_i, digits[-2..].to_i)
    rescue Date::Error
      nil
    end

    # How many prices were stored, or nil when the fetch failed
    def prices
      rows = parse(@fetcher.call(PRICES_URL)) or return
      now = Time.current
      records = rows.filter_map do |row|
        fuel = FUELS[row["產品名稱"].to_s.strip]
        price = row["參考牌價_金額"].to_d
        effective_on = self.class.roc_date(row["牌價生效日期"])
        next unless fuel && price.positive? && price < 1000 && effective_on && row["型別名稱"].to_s.include?("汽柴油零售")
        { fuel:, price:, effective_on:, source: "cpc", created_at: now, updated_at: now }
      end.uniq { [ it[:fuel], it[:effective_on] ] }
      FuelPrice.upsert_all(records, unique_by: %i[fuel effective_on source], update_only: %i[price]) if records.any?
      records.size
    end

    # How many stations are listed, or nil when the fetch failed
    def stations
      rows = parse(@fetcher.call(STATIONS_URL)) or return
      now = Time.current
      records = rows.filter_map do |row|
        code = row["站代號"].to_s.strip
        next if code.empty? || row["類別"].to_s.include?("漁船") || row["站名"].blank?
        { code:, name: row["站名"].to_s.strip, category: row["類別"].presence, city: row["縣市"].presence, district: row["鄉鎮區"].presence,
          address: row["地址"].presence, lat: row["緯度"].presence, lng: row["經度"].presence, self_service: row["刷卡自助"].to_i == 1,
          fuels: STATION_FUELS.filter_map { |key, fuel| fuel if row[key].to_i == 1 }, active: row["營業中"].to_s != "0", created_at: now, updated_at: now }
      end.uniq { it[:code] }
      return 0 if records.empty?
      CpcStation.transaction do
        CpcStation.upsert_all(records, unique_by: :code, update_only: %i[name category city district address lat lng self_service fuels active])
        CpcStation.where.not(code: records.map { it[:code] }).update_all(active: false)
      end
      records.size
    end

    private

    def parse(body)
      list = JSON.parse(body.to_s)
      list.is_a?(Array) ? list : nil
    rescue JSON::ParserError
      nil
    end
  end
end
