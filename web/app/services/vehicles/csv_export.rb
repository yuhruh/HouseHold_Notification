require "csv"

module Vehicles
  # Vehicles › Export…: one CSV for the vehicles and dates picked. The Analysis tab as tables first
  # (totals per vehicle, spend per month, km/L per full tank, discounts by kind, price per litre), then
  # every fill-up, oldest first, a Vehicle column telling whose. Either part can be left out. A BOM
  # leads, so Excel reads 中文 names right; numbers are plain so a spreadsheet can add them up; no
  # plate numbers. Headings are in the reader's language.
  class CsvExport
    BOM = "﻿".freeze
    FORMULA = /\A[=+\-@\t\r]/
    DATE = "%Y/%m/%d".freeze

    attr_reader :vehicles, :range

    # dates: this_year | last_year | last_12 | all (for the title and the file name)
    def initialize(household, vehicles:, range:, dates: "this_year", fill_ups: true, analysis: true)
      @household = household
      @range = range
      @dates = dates
      @with_fill_ups = fill_ups
      @with_analysis = analysis
      @summary = Summary.new(household, vehicles:, range:)
      # A sold vehicle only when it was used in these dates (Summary leaves it out otherwise)
      @vehicles = @summary.vehicles
      @fill_ups = @summary.fill_ups.sort_by { [ it.filled_on, it.odometer, it.id ] }
      @names = vehicles.index_by(&:id)
    end

    def to_csv
      BOM + CSV.generate do |csv|
        analysis(csv) if @with_analysis
        fill_ups(csv) if @with_fill_ups
      end
    end

    # Our Home-vehicles-2026.csv · Our Home-Family car-last-12-months-2026-12-13.csv
    def filename
      who = vehicles.one? ? vehicles.first.display_name : "vehicles"
      when_ = case @dates
      when "this_year", "last_year" then range.begin.year.to_s
      when "last_12" then "last-12-months-#{@household.today.iso8601}"
      else "all-#{@household.today.iso8601}"
      end
      "#{@household.name}-#{who}-#{when_}.csv"
    end

    # The dates, for the title row and the sheet's line: 2026 · 2025/01–2026/12 · All
    def dates_label
      case @dates
      when "this_year", "last_year" then range.begin.year.to_s
      else "#{range.begin.strftime(DATE)}–#{range.end.strftime(DATE)}"
      end
    end

    private

    def t(key, **options) = I18n.t("vehicles.export.csv.#{key}", **options)

    def analysis(csv)
      who = vehicles.one? ? vehicles.first.display_name : t("vehicles", count: vehicles.size)
      csv << [ "#{t('analysis')} · #{dates_label} · #{who}" ]
      totals(csv)
      spend_by_month(csv)
      km_per_litre(csv)
      discounts(csv)
      prices(csv)
    end

    # The tanks measured in the dates: a full fill-up in them closes each
    def tanks_in_range(vehicle) = @summary.tanks(vehicle).tanks.values.select { range.cover?(it.fill_up.filled_on) }

    def totals(csv)
      csv << [ t("totals") ]
      csv << [ t("vehicle"), t("fill_ups"), t("driven"), t("litres"), "km/L", t("spent"), t("cost_per_km"), t("saved") ]
      vehicles.each do |vehicle|
        mine = @fill_ups.select { it.vehicle_id == vehicle.id }
        tanks = tanks_in_range(vehicle)
        km = tanks.sum(&:km)
        csv << [ text(vehicle.display_name), mine.size, @summary.km(vehicle), number(mine.sum(&:litres)),
                 (one_place(km.to_d / tanks.sum(&:litres)) if km.positive?), money(mine.sum(&:paid)),
                 (one_place(tanks.sum(&:paid) / km) if km.positive?), money(mine.sum(&:saved)) ]
      end
      if vehicles.size > 1
        csv << [ t("all"), @fill_ups.size, @summary.km, number(@summary.litres), nil, money(@summary.spent), nil, money(@summary.saved) ]
      end
      csv << []
    end

    def spend_by_month(csv)
      csv << [ t("spend_by_month") ]
      csv << [ t("month"), *vehicles.map { text(it.display_name) }, (t("all") if vehicles.size > 1) ].compact
      spend = @summary.spend_by_month
      @summary.months.each_with_index do |month, i|
        amounts = vehicles.map { spend.fetch(it, [])[i] || 0 }
        next if amounts.all?(&:zero?)
        csv << [ month.strftime("%Y/%m"), *amounts.map { money(it) }, (money(amounts.sum) if vehicles.size > 1) ].compact
      end
      csv << []
    end

    def km_per_litre(csv)
      csv << [ t("km_per_litre") ]
      csv << [ t("vehicle"), t("date"), "km/L", t("average") ]
      vehicles.each do |vehicle|
        tanks = tanks_in_range(vehicle)
        next if tanks.empty?
        average = tanks.sum(&:km).to_d / tanks.sum(&:litres)
        tanks.each_with_index do |tank, i|
          csv << [ (text(vehicle.display_name) if i.zero?), tank.fill_up.filled_on.strftime(DATE), one_place(tank.km_per_litre), (one_place(average) if i.zero?) ]
        end
      end
      csv << []
    end

    def discounts(csv)
      csv << [ t("discounts") ]
      kinds = @summary.discounts_by_kind
      if kinds.empty?
        csv << [ t("no_discounts") ]
      else
        csv << [ t("kind"), t("saved"), t("fill_ups") ]
        kinds.each { |kind, amount, count| csv << [ text(kind || t("no_name")), money(amount), count ] }
      end
      csv << []
    end

    def prices(csv)
      csv << [ t("price_per_litre") ]
      csv << [ t("month"), t("fuel"), t("pump"), t("you_paid") ]
      fuels = @summary.fuels.select { |fuel| @fill_ups.any? { it.fuel == fuel } }
      by_fuel = fuels.to_h { [ it, @summary.price_by_month(it) ] }
      @summary.months.each_with_index do |month, i|
        fuels.each do |fuel|
          pump, paid = by_fuel[fuel][i]
          csv << [ month.strftime("%Y/%m"), fuel_label(fuel), one_place(pump), one_place(paid) ] if pump
        end
      end
      csv << []
    end

    def fill_ups(csv)
      csv << [ "#{t('fill_ups')} · #{@fill_ups.size}" ]
      csv << [ t("date"), t("vehicle"), t("odometer"), t("driven"), t("fuel"), t("litres"), t("full_tank"), "km/L",
               t("price"), t("discount"), t("discount_kind"), t("paid"), t("station"), t("filled_by") ]
      before = previous_readings
      @fill_ups.each do |fill_up|
        vehicle = @names[fill_up.vehicle_id]
        last = before[fill_up.vehicle_id]
        tank = @summary.tanks(vehicle).tank(fill_up)
        csv << [ fill_up.filled_on.strftime(DATE), text(vehicle.display_name), fill_up.odometer, (fill_up.odometer - last if last),
                 fuel_label(fill_up.fuel), number(fill_up.litres), t(fill_up.full_tank ? "yes" : "no"), (one_place(tank.km_per_litre) if tank),
                 number(fill_up.unit_price), (money(fill_up.saved, fill_up.currency) if fill_up.saved.positive?), text(fill_up.discount_kind),
                 money(fill_up.paid, fill_up.currency), text(fill_up.station), text(member_name(fill_up.filled_by)) ]
        before[fill_up.vehicle_id] = fill_up.odometer
      end
    end

    # Each vehicle's reading before the first fill-up in the dates: its fill-up before them, else the
    # odometer it was added with (none: the first row's Driven stays blank)
    def previous_readings
      vehicles.to_h do |vehicle|
        earlier = @household.fill_ups.where(vehicle:, filled_on: ...range.begin).maximum(:odometer)
        [ vehicle.id, earlier || (vehicle.start_odometer if vehicle.start_odometer.positive?) ]
      end
    end

    def member_name(user) = user && (user.display_name.presence || user.email_address.to_s.split("@").first)

    def fuel_label(fuel) = I18n.t("vehicles.fuels.#{fuel}")

    # A spreadsheet would run a cell starting like this as a formula
    def text(value) = value.to_s.match?(FORMULA) ? "'#{value}" : value.presence

    def number(value)
      return nil if value.nil?
      value = value.to_d
      value.frac.zero? ? value.to_i : value.to_s("F")
    end

    def one_place(value) = value.to_d.round(1).to_s("F")

    # In the household's currency a plain number; another one gets its symbol in front (US$12.5)
    def money(value, currency = @household.default_currency)
      text = number(value)
      return text if currency == @household.default_currency
      "#{(Supplies::Currency[currency] || Supplies::Currency['TWD']).symbol}#{text}"
    end
  end
end
