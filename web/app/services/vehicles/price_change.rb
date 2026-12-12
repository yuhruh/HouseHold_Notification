module Vehicles
  # What each fill-up paid per litre after the discount, against the last fill-up of the same fuel
  # (95 with 95, from any vehicle). A change under NT$0.1 is "the same". The reason says whether the
  # pump price moved, the discount did, or both.
  class PriceChange
    Change = Data.define(:delta, :pump_delta, :discount_now, :discount_before) do
      def direction = same? ? :same : (delta.positive? ? :up : :down)
      def same? = delta.abs < 0.1
      def pump_moved? = pump_delta.abs >= 0.05
      def discount_moved? = (discount_now - discount_before).abs >= 0.05

      # :pump, :discount, :both or nil (nothing to say)
      def reason
        return nil if same? && !pump_moved?
        if pump_moved? && discount_moved? then :both
        elsif discount_moved? then :discount
        elsif pump_moved? then :pump
        end
      end

      def discount_smaller? = discount_now < discount_before
    end

    def initialize(fill_ups)
      @changes = {}
      last = {}
      fill_ups.sort_by { [ it.filled_on, it.odometer, it.id.to_i ] }.each do |fill_up|
        before = last[fill_up.fuel]
        if before && fill_up.paid_per_litre && before.paid_per_litre
          @changes[fill_up.id] = Change.new(
            delta: (fill_up.paid_per_litre - before.paid_per_litre).round(1),
            pump_delta: (fill_up.unit_price - before.unit_price).round(2),
            discount_now: fill_up.discount_per_litre.round(2), discount_before: before.discount_per_litre.round(2))
        end
        last[fill_up.fuel] = fill_up
      end
    end

    def [](fill_up) = @changes[fill_up.id]
  end
end
