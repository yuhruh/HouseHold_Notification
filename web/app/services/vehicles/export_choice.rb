module Vehicles
  # What Vehicles › Export… was asked for, cleaned: which vehicles (the household's own only; none
  # given means all, or the one picked on the page), which dates (this year, last year, the last 12
  # months from the 1st, like the Fill-ups list, or all) and what (fill-ups, analysis or both; none
  # means both). Also how many fill-ups each vehicle has in each of those dates, for the sheet's line.
  class ExportChoice
    DATES = %w[this_year last_year last_12 all].freeze
    WHAT = %w[fill_ups analysis].freeze

    attr_reader :household, :vehicles, :picked, :dates, :what

    def initialize(household, params = {}, chosen: nil)
      @household = household
      active = household.vehicles.active.ordered.to_a
      @vehicles = Vehicle.name_all(active) + Vehicle.name_all(household.vehicles.where.not(archived_at: nil).ordered.to_a)
      ids = Array(params[:vehicles]).map(&:to_s)
      ids = [ chosen.id.to_s ] if ids.empty? && chosen
      @picked = @vehicles.select { ids.include?(it.id.to_s) }.presence || @vehicles
      @dates = params[:dates].to_s.presence_in(DATES) || "this_year"
      @what = (Array(params[:what]).map(&:to_s) & WHAT).presence || WHAT
    end

    def fill_ups? = what.include?("fill_ups")
    def analysis? = what.include?("analysis")
    def today = household.today
    def last_year = today.year - 1

    def range(key = dates)
      case key
      when "this_year" then today.beginning_of_year..today
      when "last_year" then Date.new(last_year).all_year
      when "last_12" then (today.beginning_of_month << 11)..today
      else (household.fill_ups.where(vehicle: picked).minimum(:filled_on) || today)..today
      end
    end

    def export = CsvExport.new(household, vehicles: picked, range:, dates:, fill_ups: fill_ups?, analysis: analysis?)

    # Every fill-up of the vehicles picked: Export… shows only when there is one
    def total = picked.sum { counts.dig(it.id, "all") || 0 }

    # { vehicle id => { "this_year" => 3, "last_year" => 40, "last_12" => 30, "all" => 60 } }
    def counts
      @counts ||= counts!
    end

    private

    def counts!
      dated = household.fill_ups.pluck(:vehicle_id, :filled_on).group_by(&:first).transform_values { it.map(&:last) }
      ranges = DATES.excluding("all").to_h { [ it, range(it) ] }
      vehicles.to_h do |vehicle|
        days = dated.fetch(vehicle.id, [])
        [ vehicle.id, ranges.transform_values { |r| days.count { r.cover?(it) } }.merge("all" => days.size) ]
      end
    end
  end
end
