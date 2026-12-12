module Vehicles
  module ScooterHelper
    # What an import would do, worked out from the file as read (a FillUpImport's vehicles and rows),
    # the user's choices so far and the household's fill-ups right now. Nothing is saved here: the
    # preview page shows the plan and the Importer carries it out (planning again inside its lock).
    #
    # - Each old vehicle goes to one of the household's (a plate that matches is picked for you), to a
    #   new one, to a new one added as sold (no match and nothing filled for over a year), or nowhere.
    # - Each fill-up is new, already here (same vehicle, day and odometer: skipped), near one logged
    #   here (same day, odometer within 5 km or litres within 0.1: the user picks), out of order (its
    #   odometer is below an earlier day's: imported unless the user skips it) or dated in the future.
    # - The old app has no "Filled to full": a fill-up whose km since the reading before ÷ litres is
    #   over 1.25× the vehicle's median is guessed to be a top-up (needs 5 readings).
    # - What was paid is kept exactly: when (price − discount) × litres isn't it, the difference is a
    #   discount on the total (or, if paid is more, the paid amount is kept as typed).
    class Planner
      TOP_UP_RATIO = 1.25
      MIN_READINGS = 5
      NEAR_KM = 5
      NEAR_LITRES = BigDecimal("0.1")
      SOLD_AFTER = 1.year

      OldVehicle = Struct.new(:key, :data, :rows, :match, :target, :default_target, keyword_init: true) do
        def name = data["name"] || key
        def kind = data["kind"]
        def first_date = rows.first&.date
        def last_date = rows.last&.date
        def odometers = rows.map(&:odometer).minmax
        def fuel = rows.last&.fuel || data["fuel"]
        def inspect = "#<OldVehicle #{key} → #{target}>"
      end

      Row = Struct.new(:id, :data, :old_vehicle, :status, :existing, :choice, :km, :ratio, :guessed_top_up, :full_tank,
                       :discount_mode, :discount_value, :paid_edited, :pump_total, :expected, keyword_init: true) do
        def date = Date.iso8601(data["date"])
        def odometer = data["odometer"]
        def litres = BigDecimal(data["litres"])
        def price = BigDecimal(data["price"])
        def discount = BigDecimal(data["discount"])
        def paid = data["paid"]
        def fuel = data["fuel"]
        def station = data["station"]
        def target = old_vehicle.target
        # Comes in as a new fill-up
        def imported? = status == :new || (status == :backwards && choice != "skip") || (status == :near && choice == "both")
        # Replaces the near one logged here
        def replaces? = status == :near && choice == "file"
        def mismatch? = (expected - paid).abs > 1
        def inspect = "#<Row #{id} #{data['date']} #{odometer} km #{status}#{' top-up' if guessed_top_up}#{' mismatch' if expected && mismatch?}>"
      end

      attr_reader :import, :household, :vehicles, :rows

      def initialize(import, household: import.household, today: household.today)
        @import = import
        @household = household
        @today = today
        @choices = import.choices || {}
        @mine = household.vehicles.ordered.to_a
        Vehicle.name_all(@mine)
        plan
      end

      def my_vehicles = @mine

      # "v12" → that vehicle; "new" / "sold" / "skip"
      def target_vehicle(target) = target.to_s.start_with?("v") ? @mine.find { "v#{it.id}" == target } : nil

      def to_import = rows.select(&:imported?)
      def replacing = rows.select(&:replaces?)
      def repeats = rows.select { it.status == :repeat }
      def nears = rows.select { it.status == :near }
      def backwards = rows.select { it.status == :backwards }
      def future = rows.select { it.status == :future }
      def skipped_vehicle = rows.select { it.status == :skipped_vehicle }
      def top_ups = rows.select { it.guessed_top_up && (it.imported? || it.replaces?) }
      def mismatches = rows.select { it.mismatch? && (it.imported? || it.replaces?) }
      def fine = rows.select { (it.imported? || it.replaces?) && !it.guessed_top_up && !it.mismatch? && it.status == :new }
      def need_a_look = rows.select { it.status == :near || it.status == :backwards || ((it.imported? || it.replaces?) && (it.guessed_top_up || it.mismatch?)) }
      def nothing_new? = to_import.empty? && replacing.empty? && nears.empty?
      def asks? = nears.any? || backwards.any?
      def discounts = to_import.select { it.discount.positive? || it.discount_mode == "total" }

      # Vehicles whose starting odometer moves to their first imported reading: [vehicle, from, to]
      def start_changes
        vehicles.filter_map do |old|
          vehicle = target_vehicle(old.target) or next
          first = rows.select { it.old_vehicle == old && (it.imported? || it.replaces?) }.map(&:odometer).min or next
          [ vehicle, vehicle.start_odometer, first ] if vehicle.start_odometer.zero? || vehicle.start_odometer > first
        end
      end

      def new_vehicles = vehicles.select { |old| %w[new sold].include?(old.target) && rows.any? { it.old_vehicle == old && it.imported? } }

      private

      def plan
        by_key = @import.rows.group_by { it["vehicle"] }
        @vehicles = @import.old_vehicles.filter_map do |data|
          list = by_key[data["key"]] or next
          old = OldVehicle.new(key: data["key"], data:, rows: [])
          old.rows = list.map { Row.new(id: it["id"], data: it, old_vehicle: old) }
          old.match = match(data)
          old.default_target = old.match ? "v#{old.match.id}" : (old.last_date < @today - SOLD_AFTER ? "sold" : "new")
          chosen = @choices.dig("vehicles", old.key).to_s
          old.target = valid_target?(chosen) ? chosen : old.default_target
          old
        end
        @rows = @vehicles.flat_map(&:rows)
        @vehicles.each { place(it) }
        @rows.each { money(it) }
      end

      # Same plate, letters and digits only, any case ("ABC-1234" is "abc1234")
      def match(data)
        plate = normal(data["plate"])
        return nil if plate.empty?
        @mine.find { normal(it.plate) == plate }
      end

      def normal(plate) = plate.to_s.upcase.gsub(/[^\p{Alnum}]/, "")

      def valid_target?(target) = %w[new sold skip].include?(target) || target_vehicle(target).present?

      # Statuses and top-up guesses for one old vehicle's fill-ups, against its target's fill-ups
      def place(old)
        if old.target == "skip"
          old.rows.each { it.status = :skipped_vehicle }
          return
        end
        target = target_vehicle(old.target)
        existing = target ? target.fill_ups.to_a : []
        seen = Set.new
        old.rows.each do |row|
          same_day = existing.select { it.filled_on == row.date }
          row.status = if row.date > @today then :future
          elsif same_day.any? { it.odometer == row.odometer } || !seen.add?([ row.date, row.odometer ]) then :repeat
          elsif (near = same_day.find { (it.odometer - row.odometer).abs <= NEAR_KM || (it.litres - row.litres).abs <= NEAR_LITRES })
            row.existing = near
            :near
          else :new
          end
          row.choice = @choices.dig("near", row.id.to_s).presence_in(%w[keep file both]) || "keep" if row.status == :near
        end
        out_of_order(old, existing)
        guess_top_ups(old, existing)
      end

      # A reading below one from an earlier day (here or in the file) is out of order
      def out_of_order(old, existing)
        readings = existing.map { [ it.filled_on, it.odometer ] } + old.rows.select { it.status == :new }.map { [ it.date, it.odometer ] }
        old.rows.each do |row|
          next unless row.status == :new
          highest = readings.select { |date, _| date < row.date }.map(&:last).max
          next unless highest && row.odometer < highest
          row.status = :backwards
          row.choice = @choices.dig("backwards", row.id.to_s).presence_in(%w[import skip]) || "import"
        end
      end

      def guess_top_ups(old, existing)
        coming = old.rows.select { it.imported? || it.replaces? }
        timeline = (existing.reject { |fill_up| coming.any? { it.replaces? && it.existing == fill_up } }.map { [ it.odometer, it.litres, nil ] } +
                    coming.map { [ it.odometer, it.litres, it ] }).sort_by(&:first)
        ratios = []
        timeline.each_cons(2) do |(before, _, _), (odometer, litres, row)|
          km = odometer - before
          next unless km.positive? && litres.positive?
          ratio = km / litres
          ratios << ratio
          if row
            row.km = km
            row.ratio = ratio
          end
        end
        median = median(ratios)
        coming.each do |row|
          row.guessed_top_up = ratios.size + 1 >= MIN_READINGS && median && row.ratio && row.ratio > median * TOP_UP_RATIO || false
          override = @choices.dig("top_up", row.id.to_s)
          row.full_tank = override.nil? ? !row.guessed_top_up : override.to_s != "1"
        end
      end

      def median(values)
        return nil if values.empty?
        sorted = values.sort
        mid = sorted.size / 2
        sorted.size.odd? ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2
      end

      # Keeps what was paid exactly, the way FillUp#work_out_paid would get there
      def money(row)
        currency = household.default_currency.presence || "TWD"
        round = ->(amount) { Supplies::Currency.round(amount, currency) }
        row.pump_total = round.(row.litres * row.price)
        per_litre_off = round.(row.discount * row.litres)
        row.expected = row.pump_total - per_litre_off
        if row.expected == row.paid
          row.discount_mode = "per_litre"
          row.discount_value = row.discount.positive? ? row.discount : nil
          row.paid_edited = false
        elsif row.pump_total >= row.paid
          row.discount_mode = "total"
          row.discount_value = row.pump_total - row.paid
          row.discount_value = nil if row.discount_value.zero?
          row.paid_edited = false
        else
          row.discount_mode = "per_litre"
          row.discount_value = nil
          row.paid_edited = true
        end
      end
    end
  end
end
