module Dashboard
  # The cards under Bills on the ledger home: Spending (this member's own month, as on the Spending
  # tab), Supplies (what needs buying, as on Supplies › All) and Vehicles (the first vehicle's km/L and
  # fill-ups). A part is in use once it has something in it: spending in the last 3 months, a supply or a
  # vehicle that isn't archived. One not in use is a starter card for those who can add to it (any member
  # for their own spending; owners and co-owners for supplies and vehicles), unless this member hid it
  # (User#dashboard_hidden)
  class Overview
    PARTS = User::DASHBOARD_PARTS
    SPENDING_WINDOW = 3.months
    SUPPLIES_SHOWN = 2
    SUPPLIES_ORDER = SuppliesHelper::STATUS_ORDER

    Spending = Data.define(:month, :total, :last_total, :top_kind, :top_total, :currency)
    Supplies = Data.define(:needing, :count)
    Vehicle = Data.define(:vehicle, :km_per_litre, :last_fill_up, :month_spent, :month_fill_ups, :currency)

    attr_reader :household, :user, :today

    def initialize(household, user:, can_write:, today: household.today)
      @household = household
      @user = user
      @can_write = can_write
      @today = today
    end

    def used?(part) = used.include?(part)

    # Parts in use, in their order
    def used
      @used ||= PARTS.select do |part|
        case part
        when "spending" then spendings.where(spent_on: (today - SPENDING_WINDOW)..).exists?
        when "supplies" then household.supplies.active.exists?
        when "vehicles" then household.vehicles.active.exists?
        end
      end
    end

    # Starter cards: not in use, can be added to, not hidden by this member
    def starters = PARTS.reject { used?(it) || !can_start?(it) || user.dashboard_hidden?(it) }

    # Hidden starters that would show again with "Show hidden cards"
    def hidden_count = PARTS.count { !used?(it) && can_start?(it) && user.dashboard_hidden?(it) }

    def can_start?(part) = part == "spending" || @can_write

    def spending
      month = Spendings::Month.new(spendings, month: today, today:)
      top_kind, top_total = month.by_kind.first
      Spending.new(month: today.beginning_of_month, total: month.total, last_total: month.last_total,
                   top_kind:, top_total:, currency: household.default_currency)
    end

    def supplies
      needing = household.supplies.active.includes(:category, :purchases, :counts, :prices).map { [ it, it.forecast(today:) ] }
        .select { |_, forecast| forecast.needs_buying? }
        .sort_by { |supply, forecast| [ SUPPLIES_ORDER.index(forecast.status), forecast.buy_by || forecast.run_out_on || Date.new(9999), supply.name ] }
      Supplies.new(needing: needing.first(SUPPLIES_SHOWN), count: needing.size)
    end

    def vehicle
      first = household.vehicles.active.ordered.first
      summary = Vehicles::Summary.new(household, vehicles: [ first ], today:)
      Vehicle.new(vehicle: first, km_per_litre: summary.tanks(first).average, last_fill_up: summary.last_fill_up(first),
                  month_spent: summary.spent, month_fill_ups: summary.fill_ups.size, currency: household.default_currency)
    end

    private
      def spendings = household.spendings.of(user)
  end
end
