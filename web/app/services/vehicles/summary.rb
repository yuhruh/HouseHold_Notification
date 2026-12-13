module Vehicles
  # The numbers behind Vehicles › Overview, Fill-ups and Analysis, for one vehicle or All (every
  # vehicle: an archived one too, in the months it was used), this month or this year: what was spent
  # on fuel, km driven, litres, what discounts saved, spend per month per vehicle (the side-by-side
  # bars), discounts by kind, and the price per litre at the pump and after discounts. Given a range
  # (Vehicles › Export…), the same numbers over those dates instead, a month for every month in them.
  class Summary
    PERIODS = %w[month year].freeze
    MONTHS_SHOWN = 6 # the month view's chart: this month and the 5 before

    attr_reader :household, :vehicles, :period, :today

    def initialize(household, vehicles:, period: "month", today: household.today, range: nil)
      @household = household
      @range = range
      @period = period.to_s.presence_in(PERIODS) || "month"
      @today = today
      @all_fill_ups = household.fill_ups.where(vehicle_id: vehicles.map(&:id)).to_a
      # All: a vehicle sold since still shows in the months it was used
      @vehicles = vehicles.select { |vehicle| !vehicle.archived? || @all_fill_ups.any? { it.vehicle_id == vehicle.id && months_range.cover?(it.filled_on) } }
    end

    def range = @range || (period == "year" ? today.all_year : today.all_month)
    def previous_range = period == "year" ? (today - 1.year).all_year : today.prev_month.all_month

    def fill_ups = @fill_ups ||= in_range(range)
    def spent = sum(fill_ups, &:paid)
    def previous_spent = sum(in_range(previous_range), &:paid)
    def litres = sum(fill_ups, &:litres)
    def saved = sum(fill_ups, &:saved)

    # km driven in the period: each vehicle's last reading in it less the reading before it
    def km(vehicle = nil)
      return @vehicles.sum { km(it) } unless vehicle
      mine = @all_fill_ups.select { it.vehicle_id == vehicle.id }
      inside = mine.select { range.cover?(it.filled_on) }.map(&:odometer)
      return 0 if inside.empty?
      before = mine.select { it.filled_on < range.begin }.map(&:odometer).max ||
               (vehicle.start_odometer if vehicle.start_odometer.positive?) || inside.min
      [ inside.max - before, 0 ].max
    end

    def spent_by(vehicle) = sum(fill_ups.select { it.vehicle_id == vehicle.id }, &:paid)

    # The vehicle's latest fill-up, of any date (Overview's card: "Last fill-up")
    def last_fill_up(vehicle) = @all_fill_ups.select { it.vehicle_id == vehicle.id }.max_by { [ it.filled_on, it.odometer ] }

    def tanks(vehicle) = (@tanks ||= {})[vehicle.id] ||= Tanks.new(vehicle, @all_fill_ups.select { it.vehicle_id == vehicle.id })

    # The months on the charts: the last 6 (month view) or this year's 12
    def months
      @months ||= if @range
        first = @range.begin.beginning_of_month
        (0..((@range.end.year * 12 + @range.end.month) - (first.year * 12 + first.month))).map { first >> it }
      elsif period == "year"
        (1..12).map { Date.new(today.year, it, 1) }
      else
        (MONTHS_SHOWN - 1).downto(0).map { today.beginning_of_month << it }
      end
    end

    def months_range = @range || (months.first..months.last.end_of_month)

    # { vehicle => [spend in each of the months] }
    def spend_by_month
      @vehicles.to_h do |vehicle|
        mine = @all_fill_ups.select { it.vehicle_id == vehicle.id }
        [ vehicle, months.map { |month| sum(mine.select { month.all_month.cover?(it.filled_on) }, &:paid) } ]
      end
    end

    # What discounts saved this year (or in the range), by where they came from, the largest first
    def discounts_by_kind
      in_range(@range || today.all_year).select { it.saved.positive? }.group_by(&:discount_kind)
        .map { |kind, list| [ kind, sum(list, &:saved), list.size ] }.sort_by { -it[1] }
    end

    def fuels = @all_fill_ups.map(&:fuel).uniq.sort_by { Vehicle::FUELS.index(it) }

    # Per month for one fuel: [pump price, what you paid] per litre (nil in a month without it)
    def price_by_month(fuel)
      months.map do |month|
        list = @all_fill_ups.select { it.fuel == fuel && month.all_month.cover?(it.filled_on) }
        litres = sum(list, &:litres)
        next [ nil, nil ] if litres.zero?
        [ (sum(list) { it.unit_price * it.litres } / litres).round(1), (sum(list, &:paid) / litres).round(1) ]
      end
    end

    private

    def in_range(dates)
      ids = @vehicles.map(&:id)
      @all_fill_ups.select { dates.cover?(it.filled_on) && ids.include?(it.vehicle_id) }
    end

    def sum(list, &block) = list.sum(0.to_d, &block)
  end
end
