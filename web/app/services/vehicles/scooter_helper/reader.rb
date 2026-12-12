require "sqlite3"

module Vehicles
  module ScooterHelper
    # Reads a Scooter Helper (機車小幫手) backup: a SQLite file with the vehicles in scooter_table and
    # the fill-ups in fuel_table. The column names don't say what's in them: `liter` is the price per
    # litre, `volume` the litres, `discount` the discount per litre and `dollar` what was paid.
    # Opened read-only with an untrusted schema, and only these two tables are read (a view or a
    # trigger with their names is refused). Returns plain hashes, the decimals as strings, ready for
    # the preview's jsonb columns; raises Unreadable with a reason the page can show
    class Reader
      class Unreadable < StandardError
        attr_reader :reason

        def initialize(reason)
          @reason = reason
          super(reason.to_s)
        end
      end

      MAX_BYTES = 10.megabytes
      MAX_ROWS = 20_000
      HEADER = "SQLite format 3\0".b
      VEHICLE_COLUMNS = %w[scooter brand license product_date category fuel_type gas_station].freeze
      FUEL_COLUMNS = %w[_id dollar km liter category date scooter volume discount].freeze
      # The old app's station codes; anything else is kept as typed
      STATIONS = { "cpc" => "中油", "fpcc" => "台塑", "npc" => "台塑" }.freeze

      Result = Data.define(:vehicles, :rows, :service_count, :dropped)

      def self.call(path) = new(path).call

      def initialize(path)
        @path = path.to_s
      end

      def call
        raise Unreadable, :too_large if File.size(@path) > MAX_BYTES
        raise Unreadable, :not_sqlite unless File.binread(@path, HEADER.bytesize) == HEADER

        db = SQLite3::Database.new(@path, readonly: true)
        begin
          db.execute("PRAGMA trusted_schema = OFF")
          tables = db.execute("SELECT name FROM sqlite_master WHERE type = 'table'").flatten
          raise Unreadable, :not_backup unless (%w[scooter_table fuel_table] - tables).empty?
          check_columns(db, "scooter_table", VEHICLE_COLUMNS)
          check_columns(db, "fuel_table", FUEL_COLUMNS)
          raise Unreadable, :too_many if db.get_first_value("SELECT COUNT(*) FROM fuel_table").to_i > MAX_ROWS

          vehicles = db.execute("SELECT #{VEHICLE_COLUMNS.join(', ')} FROM scooter_table ORDER BY _id").map { vehicle(VEHICLE_COLUMNS.zip(it).to_h) }
          rows = []
          dropped = 0
          db.execute("SELECT #{FUEL_COLUMNS.join(', ')} FROM fuel_table ORDER BY date, _id").each do |values|
            fill_up = row(FUEL_COLUMNS.zip(values).to_h, vehicles)
            fill_up ? rows << fill_up : dropped += 1
          end
          raise Unreadable, :no_fill_ups if rows.empty?
          service_count = tables.include?("maintain_table") ? db.get_first_value("SELECT COUNT(*) FROM maintain_table").to_i : 0
          Result.new(vehicles: with_fill_up_vehicles(vehicles, rows), rows:, service_count:, dropped:)
        ensure
          db.close
        end
      rescue SQLite3::Exception
        raise Unreadable, :not_backup
      end

      private

      def check_columns(db, table, wanted)
        have = db.execute("SELECT name FROM pragma_table_info(?)", [ table ]).flatten
        raise Unreadable, :not_backup unless (wanted - have).empty?
      end

      def vehicle(values)
        name = text(values["scooter"], 30)
        {
          "key" => text(values["scooter"], 200),
          "name" => name,
          "brand" => text(values["brand"], 40),
          "plate" => text(values["license"], 12),
          "year" => year(values["product_date"]),
          "kind" => values["category"].to_s.include?("car") ? "car" : "scooter",
          "fuel" => fuel(values["fuel_type"]) || "95",
          "station" => station(values["gas_station"])
        }
      end

      # One fill-up, or nil when it can't be one (no date, no litres, no odometer)
      def row(values, vehicles)
        date = Date.iso8601(values["date"].to_s) rescue nil
        litres = decimal(values["volume"])
        price = decimal(values["liter"])
        odometer = values["km"].to_f.round
        return nil unless date && litres&.positive? && price && !price.negative? && odometer.between?(0, Vehicle::MAX_ODOMETER - 1)
        return nil if litres >= 1000 || price >= 1000

        key = text(values["scooter"], 200)
        owner = vehicles.find { it["key"] == key }
        name = values["category"].to_s
        {
          "id" => values["_id"].to_i,
          "vehicle" => key,
          "date" => date.iso8601,
          "odometer" => odometer,
          "litres" => litres.to_s("F"),
          "price" => price.to_s("F"),
          "discount" => (decimal(values["discount"]) || 0).abs.to_s("F"),
          "paid" => values["dollar"].to_i.clamp(0, FillUp::MAX_AMOUNT - 1),
          "fuel" => fuel(name) || owner&.dig("fuel") || "95",
          "station" => name.include?("台塑") ? "台塑" : owner&.dig("station")
        }
      end

      # A fill-up whose vehicle isn't in scooter_table still gets one, so nothing is lost
      def with_fill_up_vehicles(vehicles, rows)
        missing = rows.map { it["vehicle"] }.uniq - vehicles.map { it["key"] }
        vehicles + missing.map { |key| { "key" => key, "name" => text(key, 30), "brand" => nil, "plate" => nil, "year" => nil, "kind" => "scooter", "fuel" => rows.find { it["vehicle"] == key }["fuel"], "station" => nil } }
      end

      def fuel(name)
        case name.to_s
        when /\A\s*(92|95|98)/ then Regexp.last_match(1)
        when /柴油|diesel/i then "diesel"
        end
      end

      def station(code)
        code = code.to_s.strip
        return nil if code.empty?
        STATIONS.fetch(code.downcase) { text(code, 60) }
      end

      def year(date)
        year = date.to_s[/\A\d{4}/].to_i
        year if year.between?(1950, Date.current.year + 1)
      end

      # The app stored floats (25.5299530029297): two decimals are what was meant
      def decimal(value)
        return nil if value.nil? || value.to_s.strip.empty?
        BigDecimal(value.to_s).round(2)
      rescue ArgumentError
        nil
      end

      def text(value, max)
        value = value.to_s.strip
        value.empty? ? nil : value.first(max)
      end
    end
  end
end
