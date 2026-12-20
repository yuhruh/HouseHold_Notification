require "sqlite3"

module Spendings
  module Cwmoney
    # Reads a CWMoney (記帳城市) backup (.iDB): a SQLite file with every entry in rec_table, its
    # categories in kind_table, sub-categories in kinds_table and accounts in acc_table. An entry's
    # i_kind / i_kinds / i_account are ids into those; i_date is the day as Unix seconds (midnight where
    # it was logged); i_type 1 is spending, anything else income; i_rate is the account's rate to the
    # main currency (1 unless the account is in another currency). Opened read-only with an untrusted
    # schema, and only these four tables are read. Returns plain hashes, decimals as strings, ready for
    # the preview's jsonb columns; raises Unreadable with a reason the page can show
    class Reader
      class Unreadable < StandardError
        attr_reader :reason

        def initialize(reason)
          @reason = reason
          super(reason.to_s)
        end
      end

      MAX_BYTES = 30.megabytes
      MAX_ROWS = 50_000
      HEADER = "SQLite format 3\0".b
      TABLES = {
        "rec_table" => %w[_id i_money i_date i_kind i_kinds i_account i_remark i_type i_create i_invoice i_rate],
        "kind_table" => %w[_id kindtext sort],
        "kinds_table" => %w[_id kindid kindstext],
        "acc_table" => %w[_id acctext accrate accsort]
      }.freeze
      INVOICE = /\A([A-Z]{2}-?\d{8})/

      Result = Data.define(:kinds, :accounts, :rows, :skipped)

      def self.call(...) = new(...).call

      def initialize(path, time_zone: Time.zone)
        @path = path.to_s
        @zone = time_zone.is_a?(String) ? ActiveSupport::TimeZone[time_zone] || Time.zone : time_zone
      end

      def call
        raise Unreadable, :too_large if File.size(@path) > MAX_BYTES
        raise Unreadable, :not_sqlite unless File.binread(@path, HEADER.bytesize) == HEADER

        db = SQLite3::Database.new(@path, readonly: true)
        begin
          db.execute("PRAGMA trusted_schema = OFF")
          tables = db.execute("SELECT name FROM sqlite_master WHERE type = 'table'").flatten
          raise Unreadable, :not_backup unless (TABLES.keys - tables).empty?
          TABLES.each { |table, columns| check_columns(db, table, columns) }
          raise Unreadable, :too_many if db.get_first_value("SELECT COUNT(*) FROM rec_table").to_i > MAX_ROWS

          kinds = db.execute("SELECT _id, kindtext FROM kind_table ORDER BY sort, _id").to_h { |id, name| [ id.to_s, text(name, 20) || "?" ] }
          subs = db.execute("SELECT _id, kindstext FROM kinds_table").to_h { |id, name| [ id.to_s, text(name, 20) ] }
          accounts = db.execute("SELECT _id, acctext, accrate FROM acc_table ORDER BY accsort, _id").to_h { |id, name, rate| [ id.to_s, { "name" => text(name, 40) || "?", "rate" => decimal(rate)&.to_s("F") } ] }
          rows = []
          skipped = Hash.new(0)
          db.execute("SELECT #{TABLES['rec_table'].join(', ')} FROM rec_table ORDER BY i_date, _id").each do |values|
            values = TABLES["rec_table"].zip(values).to_h
            reason = skip_reason(values)
            next skipped[reason] += 1 if reason
            rows << row(values, subs)
          end
          raise Unreadable, :no_spending if rows.empty?
          Result.new(kinds: listed(kinds, rows, "kind") { |id, name| { "id" => id, "name" => name, "subs" => top_subs(rows, id) } },
                     accounts: listed(accounts, rows, "account") { |id, account| account.merge("id" => id) },
                     rows:, skipped: skipped.to_h)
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

      # Why an entry can't be a spending here, or nil: income, no day, nothing paid, or too much
      def skip_reason(values)
        return "income" unless values["i_type"].to_s == "1"
        return "no_date" unless day(values["i_date"])
        amount = amount(values)
        return "zero" unless amount&.positive?
        "too_large" if amount >= Spending::MAX_AMOUNT
      end

      def row(values, subs)
        rate = decimal(values["i_rate"])
        {
          "key" => "#{values['_id']}-#{values['i_create']}",
          "date" => day(values["i_date"]).iso8601,
          "amount" => amount(values).to_s("F"),
          "original" => (decimal(values["i_money"]).to_s("F") if rate && rate != 1),
          "rate" => (rate.to_s("F") if rate && rate != 1),
          "kind" => values["i_kind"].to_s,
          "sub" => subs[values["i_kinds"].to_s],
          "account" => values["i_account"].to_s,
          "remark" => text(values["i_remark"], 400),
          "invoice" => values["i_invoice"].to_s[INVOICE, 1]
        }
      end

      # In the main currency: an entry from an account in another currency is converted at its own rate
      def amount(values)
        money = decimal(values["i_money"])
        return nil unless money
        rate = decimal(values["i_rate"])
        rate && rate.positive? && rate != 1 ? BigDecimal((money * rate).round) : money
      end

      def day(seconds)
        seconds = Integer(seconds.to_s, exception: false)
        return nil unless seconds&.between?(0, 4_102_444_800)
        Time.at(seconds).in_time_zone(@zone).to_date
      end

      # Only the categories and accounts that a spending uses, the most used first, with how many
      def listed(all, rows, key)
        counts = rows.map { it[key] }.tally
        counts.sort_by { |id, count| [ -count, id.to_i ] }.map do |id, count|
          yield(id, all.fetch(id) { key == "kind" ? "?" : { "name" => "?", "rate" => nil } }).merge("count" => count)
        end
      end

      def top_subs(rows, kind) = rows.select { it["kind"] == kind }.filter_map { it["sub"] }.tally.max_by(3) { it.last }.map(&:first)

      def decimal(value)
        return nil if value.nil? || value.to_s.strip.empty?
        BigDecimal(value.to_s.strip).round(2)
      rescue ArgumentError
        nil
      end

      def text(value, max)
        value = value.to_s.squish
        value.empty? ? nil : value.first(max)
      end
    end
  end
end
