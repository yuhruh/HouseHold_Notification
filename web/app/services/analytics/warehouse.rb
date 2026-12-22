# Fills the analytics star schema (dim_ and fct_ tables) from the app's own tables. Counts only:
# no titles, amounts, notes, names or emails. Households and users appear only by key: the first 16 hex
# of SHA-256(secret:kind:id), with a secret derived from secret_key_base, so a row can't be traced
# back without the server's secret, and deleting a household or account leaves anonymous counts.
# (Changing secret_key_base changes every key and breaks the history in two.)
#
# Facts come from db/analytics/<table>.sql, one file per fact table, each with its grain at the top.
#   build(from, to) — rebuilds the dimensions, then every fact table except the snapshot for those
#                     days: delete the days, insert them again, in one transaction. Running it twice
#                     gives the same rows; a deleted bill disappears from the count.
#   snapshot(day)   — fct_member_snapshot for today. sessions.last_seen_at keeps only the latest visit,
#                     so it can't be rebuilt later: AnalyticsSnapshotJob runs it every hour.
# Days are Asia/Taipei days. bin/rails analytics:backfill | analytics:build[from,to] | analytics:snapshot
module Analytics
  class Warehouse
    ZONE = "Asia/Taipei"
    SQL_DIR = Rails.root.join("db/analytics")
    # Rebuilt by build; fct_member_snapshot is not (see snapshot)
    FACTS = {
      "fct_household_day" => FctHouseholdDay,
      "fct_feature_use" => FctFeatureUse,
      "fct_reminder_day" => FctReminderDay
    }.freeze
    # The nightly job rebuilds this many days back, so late changes land: a bill marked paid today
    # with last week's paid_on, a reminder resent days later
    LATE_DAYS = 35

    # dim_feature: every feature_key db/analytics/fct_feature_use.sql writes
    FEATURES = {
      "bills.add" => [ "bills", "Add a bill" ],
      "bills.mark_paid" => [ "bills", "Mark paid" ],
      "bills.sync" => [ "bills", "Utility sync (gas, power, water)" ],
      "bills.template" => [ "bills", "Recurring template" ],
      "bills.import" => [ "bills", "Import CSV" ],
      "bills.resend" => [ "bills", "Resend a reminder" ],
      "spending.add" => [ "spending", "Add spending" ],
      "spending.import" => [ "spending", "Import from another app" ],
      "vehicles.fill_up" => [ "vehicles", "Log a fill-up" ],
      "vehicles.import" => [ "vehicles", "Import from another app" ],
      "vehicles.add" => [ "vehicles", "Add a vehicle" ]
    }.freeze

    class << self
      def today = Time.find_zone(ZONE).today

      def date_key(date) = date.strftime("%Y%m%d").to_i

      def key(kind, id) = Digest::SHA256.hexdigest("#{secret}:#{kind}:#{id}")[0, 16]

      def secret
        @secret ||= Rails.application.key_generator.generate_key("analytics keys", 32).unpack1("H*")
      end

      # The country a time zone belongs to (Europe/Madrid → "ES"), or nil (Etc/UTC)
      def country(time_zone) = country_by_zone[time_zone]

      # The first day anything could have happened: the oldest household (never after today)
      def first_day
        [ Household.minimum(:created_at)&.in_time_zone(ZONE)&.to_date, today ].compact.min
      end

      # Rebuilds every fact table but the snapshot for from..to. Returns { table => rows in range }
      def build(from, to)
        from, to = from.to_date, to.to_date
        raise ArgumentError, "#{from} is after #{to}" if from > to

        days = date_key(from)..date_key(to)
        ActiveRecord::Base.transaction do
          refresh_dimensions(from, to)
          FACTS.to_h do |table, model|
            model.where(date_key: days).delete_all
            run(table, table == "fct_reminder_day" ? [ from, to ] : [ from, to, secret ])
            [ table, model.where(date_key: days).count ]
          end
        end
      end

      # fct_member_snapshot for day: every member, active or not; once active, active for the day
      def snapshot(day = today)
        day = day.to_date
        ActiveRecord::Base.transaction do
          refresh_dimensions(day, day)
          run("fct_member_snapshot", [ day, secret ])
        end
        FctMemberSnapshot.where(date_key: date_key(day)).group(:was_active).count
      end

      def refresh_dimensions(from, to)
        DimDate.upsert_all((from..to).map { |d| date_row(d) }, unique_by: :date_key)
        DimFeature.upsert_all(FEATURES.map { |feature_key, (area, name)| { feature_key:, area:, name: } }, unique_by: :feature_key)
        households = household_rows
        DimHousehold.upsert_all(households, unique_by: :household_key) if households.any?
        users = user_rows
        DimUser.upsert_all(users, unique_by: :user_key) if users.any?
      end

      private
        def connection = ActiveRecord::Base.connection

        def run(table, binds)
          connection.exec_query(SQL_DIR.join("#{table}.sql").read, "analytics:#{table}", binds)
        end

        def date_row(date)
          { date_key: date_key(date), date:, week_start: date.beginning_of_week(:monday), month_start: date.beginning_of_month,
            is_weekend: date.saturday? || date.sunday? }
        end

        def household_rows
          Household.includes(memberships: :user).map do |household|
            members = household.memberships.map(&:user)
            owner = household.memberships.find { |m| m.role == "owner" }&.user
            { household_key: key(:household, household.id), created_on: household.created_at.in_time_zone(ZONE).to_date,
              member_count: members.size, country_code: country(owner&.time_zone), is_demo: members.any?(&:demo) }
          end
        end

        # People who finished signing up (an unconfirmed sign-up has no email_address yet)
        def user_rows
          User.where.not(email_address: nil).map do |user|
            { user_key: key(:user, user.id), signed_up_on: user.created_at.in_time_zone(ZONE).to_date,
              country_code: country(user.time_zone), is_demo: user.demo }
          end
        end

        def country_by_zone
          @country_by_zone ||= TZInfo::Country.all.each_with_object({}) do |country, map|
            country.zone_identifiers.each { |zone| map[zone] ||= country.code }
          end.freeze
        end
    end
  end
end
