module Vehicles
  # The stations a household fills up at, for Log a fill-up. Per station (its name, case and spaces
  # aside): the brand and 中油 station code it was last saved with, whether that 中油 station has
  # self-service pumps, the last fill-up's discount there, and the last price per litre typed there for
  # each fuel (for brands with no price feed). The Where buttons are the 3 used most in the past year,
  # plus the one the form opens on. `except`: the fill-up being edited, left out
  class FillUpStations
    BUTTONS = 3

    def initialize(household, except: nil)
      @household = household
      @except = except
    end

    # { "中油 民生站" => { name:, brand:, code:, self_service:, discount: { mode:, value:, kind: } | nil, prices: { "95" => 31.9 } } }
    def info
      @info ||= begin
        rows = scope.order(:filled_on, :odometer, :id).pluck(:station, :brand, :cpc_station_code, :discount_mode, :discount_value, :discount_kind, :fuel, :unit_price, :price_source)
        map = rows.each_with_object({}) do |(station, brand, code, mode, value, kind, fuel, price, source), all|
          entry = all[FillUp.station_key(station)] ||= { name: station, brand: nil, code: nil, self_service: false, discount: nil, prices: {} }
          entry[:name] = station
          entry[:brand] = brand if brand
          entry[:code] = code if code
          entry[:discount] = value ? { mode:, value: value.to_f, kind: } : nil
          entry[:prices][fuel] = price.to_f if source == "typed"
        end
        self_serve = CpcStation.where(code: map.values.filter_map { it[:code] }, self_service: true).pluck(:code).to_set
        map.each_value { it[:self_service] = self_serve.include?(it[:code]) }
      end
    end

    # The Where buttons: the most used in the past year (latest first on a tie), with `current` among them
    def buttons(current = nil)
      since = @household.today - 1.year
      counts = scope.where(filled_on: since..).group(:station).count.transform_keys { FillUp.station_key(it) }
      keys = counts.sort_by { |key, count| [ -count, -(last_used[key] || 0) ] }.map(&:first).select { info.key?(it) }.first(BUTTONS)
      current_key = FillUp.station_key(current) if current.present?
      keys = (keys.first(BUTTONS - 1) + [ current_key ]) if current_key && info.key?(current_key) && keys.exclude?(current_key)
      keys.map { info[it].merge(key: it) }
    end

    # Discounts had before, the most recent first: [{ mode:, value:, kind: }], at most 5
    def past_discounts
      @household.fill_ups.where.not(id: @except&.id).where.not(discount_value: nil).order(filled_on: :desc, id: :desc).limit(60).pluck(:discount_mode, :discount_value, :discount_kind)
        .map { |mode, value, kind| { mode:, value: value.to_f, kind: } }.uniq.first(5)
    end

    private

    def scope = @household.fill_ups.where.not(station: nil).where.not(id: @except&.id)

    def last_used
      @last_used ||= scope.group(:station).maximum(:filled_on).to_h { |station, on| [ FillUp.station_key(station), on.jd ] }
    end
  end
end
