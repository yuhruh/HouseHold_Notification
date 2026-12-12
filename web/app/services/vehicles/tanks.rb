module Vehicles
  # km/L for one vehicle, from full tank to full tank: a full fill-up's km since the previous full one,
  # divided by every litre put in after that one up to and including it. A top-up's litres (and what
  # it cost) count in the next full tank. The first full fill-up has nothing to measure from, and one
  # after a missed fill-up ("I missed one before this") isn't measured either, so a forgotten log
  # never doubles the km/L.
  class Tanks
    # One measured tank: the full fill-up that closes it, the km and litres in it, what they cost
    Tank = Data.define(:fill_up, :km, :litres, :paid) do
      def km_per_litre = km / litres
      def cost_per_km = paid / km
    end

    LOW = 0.05 # a tank this far below the average is flagged ("6% low")
    RECENT = 5 # the average is over the last 5 measured tanks

    attr_reader :tanks

    def initialize(vehicle, fill_ups = nil)
      @vehicle = vehicle
      @fill_ups = (fill_ups || vehicle.fill_ups.to_a).sort_by { [ it.odometer, it.filled_on, it.id.to_i ] }
      @tanks = {}
      @top_ups = {}
      walk
    end

    def tank(fill_up) = @tanks[fill_up.id]

    # The full fill-up a top-up's litres went into (nil until there is one)
    def counted_in(fill_up) = @top_ups[fill_up.id]

    def recent = @tanks.values.last(RECENT)

    # km/L over the last 5 tanks: all their km over all their litres
    def average
      return nil if recent.empty?
      recent.sum(&:km).to_d / recent.sum(&:litres)
    end

    def cost_per_km
      return nil if recent.empty?
      recent.sum(&:paid).to_d / recent.sum(&:km)
    end

    def last = @tanks.values.last

    # How far below the average a tank is, in whole percent, when it's 5% or more (needs 3 tanks)
    def low_percent(fill_up)
      tank = tank(fill_up)
      return nil unless tank && @tanks.size >= 3 && average
      below = (average - tank.km_per_litre) / average
      (below * 100).round if below >= LOW
    end

    private

    def walk
      last_full = nil
      litres = paid = 0.to_d
      broken = false
      waiting = []
      @fill_ups.each do |fill_up|
        litres += fill_up.litres
        paid += fill_up.paid
        broken ||= fill_up.missed_before
        if fill_up.full_tank
          if last_full && !broken && fill_up.odometer > last_full.odometer
            @tanks[fill_up.id] = Tank.new(fill_up:, km: fill_up.odometer - last_full.odometer, litres:, paid:)
          end
          waiting.each { @top_ups[it.id] = fill_up }
          last_full = fill_up
          litres = paid = 0.to_d
          broken = false
          waiting = []
        else
          waiting << fill_up
        end
      end
    end
  end
end
