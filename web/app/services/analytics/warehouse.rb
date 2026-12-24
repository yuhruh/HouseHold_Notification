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
#                     fct_signup_journey is upserted whole each time (its steps fill in later).
#                     fct_page_visit only goes back as far as page_visits keeps (KEEP_DAYS): older
#                     days keep the rows they have.
#   prune           — deletes page_visits, and signup_journeys that never signed up, after KEEP_DAYS.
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
      "fct_reminder_day" => FctReminderDay,
      "fct_user_area_day" => FctUserAreaDay,
      "fct_page_visit" => FctPageVisit
    }.freeze
    # Facts whose SQL takes no key secret, and those that take the zone → country map too
    WITHOUT_SECRET = %w[fct_reminder_day fct_page_visit].freeze
    WITH_ZONES = %w[fct_page_visit].freeze
    # page_visits and unfinished signup_journeys are deleted after this many days
    KEEP_DAYS = 90
    # The nightly job rebuilds this many days back, so late changes land: a bill marked paid today
    # with last week's paid_on, a reminder resent days later
    LATE_DAYS = 35
    # Old zone names Chrome still sends (ICU keeps them), and today's names. Not every server has the
    # old names' zone files (Ubuntu 24.04 moved them to tzdata-legacy), so they're listed here
    OLD_ZONES = {
      "Asia/Calcutta" => "Asia/Kolkata", "Asia/Katmandu" => "Asia/Kathmandu", "Asia/Saigon" => "Asia/Ho_Chi_Minh",
      "Asia/Rangoon" => "Asia/Yangon", "Europe/Kiev" => "Europe/Kyiv", "America/Buenos_Aires" => "America/Argentina/Buenos_Aires",
      "America/Catamarca" => "America/Argentina/Catamarca", "America/Cordoba" => "America/Argentina/Cordoba",
      "America/Jujuy" => "America/Argentina/Jujuy", "America/Mendoza" => "America/Argentina/Mendoza",
      "America/Indianapolis" => "America/Indiana/Indianapolis", "America/Louisville" => "America/Kentucky/Louisville",
      "America/Godthab" => "America/Nuuk", "Atlantic/Faeroe" => "Atlantic/Faroe", "Pacific/Truk" => "Pacific/Chuuk",
      "Pacific/Ponape" => "Pacific/Pohnpei", "Pacific/Enderbury" => "Pacific/Kanton", "Asia/Dacca" => "Asia/Dhaka",
      "Asia/Thimbu" => "Asia/Thimphu", "Asia/Ulan_Bator" => "Asia/Ulaanbaatar", "Asia/Macao" => "Asia/Macau"
    }.freeze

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
      "vehicles.add" => [ "vehicles", "Add a vehicle" ],
      "supplies.used" => [ "supplies", "Tap Used" ],
      "supplies.buy" => [ "supplies", "Record a purchase" ],
      "supplies.add" => [ "supplies", "Add an item" ],
      "supplies.receipt" => [ "supplies", "Scan an invoice" ],
      "supplies.price" => [ "supplies", "Record a price" ],
      "supplies.barcode" => [ "supplies", "Link a barcode" ],
      # Counted as they happen (FeatureUse), from the day step 2 went live
      "bills.scan" => [ "bills", "Scan a bill's barcodes or PDF" ],
      "spending.find" => [ "spending", "Find" ],
      "spending.export" => [ "spending", "Export CSV" ],
      "vehicles.scan" => [ "vehicles", "Scan a fuel receipt" ],
      "vehicles.stations" => [ "vehicles", "Search gas stations" ],
      "vehicles.export" => [ "vehicles", "Export CSV" ],
      "supplies.search" => [ "supplies", "Search items" ],
      "supplies.plan" => [ "supplies", "Plan a purchase" ],
      "supplies.scan" => [ "supplies", "Scan a product barcode" ]
    }.freeze
    # Where visitors come from: a source is "search" or "social" if its name (utm_source) or its
    # site's name has one of these words; any other site is "referral", any other utm_source "campaign"
    SOURCE_WORDS = {
      "search" => %w[google bing duckduckgo yahoo baidu ecosia yandex naver],
      "social" => %w[facebook instagram linkedin lnkd t.co x.com twitter threads reddit youtube line ptt dcard]
    }.freeze

    # The place a source is from, so a site's names count as one (Stats): lnkd.in, linkedin.com, the
    # LinkedIn app (com.linkedin.android) and ?utm_source=linkedin are all "linkedin". Anything else is itself
    PLACES = {
      "linkedin" => %w[linkedin lnkd], "line" => %w[line line.me], "facebook" => %w[facebook fb], "instagram" => %w[instagram],
      "x" => %w[t.co x.com twitter], "threads" => %w[threads], "google" => %w[google], "bing" => %w[bing], "youtube" => %w[youtube]
    }.freeze

    class << self
      def today = Time.find_zone(ZONE).today

      def date_key(date) = date.strftime("%Y%m%d").to_i

      def key(kind, id) = Digest::SHA256.hexdigest("#{secret}:#{kind}:#{id}")[0, 16]

      def secret
        @secret ||= Rails.application.key_generator.generate_key("analytics keys", 32).unpack1("H*")
      end

      # The country a time zone belongs to (Europe/Madrid → "ES", Asia/Calcutta → "IN"), or nil (Etc/UTC)
      def country(time_zone) = country_by_zone[time_zone.to_s]

      # The first day anything could have happened: the oldest household (never after today)
      def first_day
        [ Household.minimum(:created_at)&.in_time_zone(ZONE)&.to_date, today ].compact.min
      end

      # Rebuilds every fact table but the snapshot for from..to. Returns { table => rows in range }
      def build(from, to)
        from, to = from.to_date, to.to_date
        raise ArgumentError, "#{from} is after #{to}" if from > to

        ActiveRecord::Base.transaction do
          refresh_dimensions(from, to)
          counts = FACTS.to_h do |table, model|
            first = table == "fct_page_visit" ? [ from, today - KEEP_DAYS ].max : from
            days = date_key(first)..date_key(to)
            model.where(date_key: days).delete_all
            binds = [ first, to ]
            binds << secret unless WITHOUT_SECRET.include?(table)
            binds << zones_json if WITH_ZONES.include?(table)
            run(table, binds) if first <= to
            [ table, model.where(date_key: date_key(from)..date_key(to)).count ]
          end
          run("fct_signup_journey", [ secret, zones_json ])
          counts.merge("fct_signup_journey" => FctSignupJourney.count)
        end
      end

      # Deletes the raw rows kept only KEEP_DAYS: page visits, and ways to sign up that never did.
      # Returns how many of each
      def prune
        cutoff = today - KEEP_DAYS
        { "page_visits" => PageVisit.where(visited_on: ...cutoff).delete_all,
          "signup_journeys" => SignupJourney.unfinished.where(first_seen_at: ...cutoff.in_time_zone(ZONE)).delete_all }
      end

      # "search", "social", "referral", "campaign", or the source itself (direct, internal, invitation)
      def source_kind(source)
        source = source.to_s
        return source if %w[direct internal invitation].include?(source)

        found = SOURCE_WORDS.find { |_, words| matches?(source, words) }
        found&.first || (source.include?(".") ? "referral" : "campaign")
      end

      # A word with a dot is a site (t.co, and its subdomains); without, any part of the name (lm.facebook.com)
      def matches?(source, words)
        parts = source.split(".")
        words.any? { |word| word.include?(".") ? source == word || source.end_with?(".#{word}") : parts.include?(word) }
      end

      def place(source)
        source = source.to_s
        PLACES.find { |_, words| matches?(source, words) }&.first || source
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
        DimFeature.upsert_all(FEATURES.map { |feature_key, (area, name)| { feature_key:, area:, name:, from_history: !FeatureUse::KEYS.include?(feature_key) } },
          unique_by: :feature_key)
        sources = (PageVisit.distinct.pluck(:source) | SignupJourney.distinct.pluck(:source))
        DimSource.upsert_all(sources.map { { source_key: it, kind: source_kind(it) } }, unique_by: :source_key) if sources.any?
        DimCountry.upsert_all(TZInfo::Country.all.map { { country_code: it.code, name: it.name } }, unique_by: :country_code)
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

        # { "Europe/Madrid" => "ES", … } as JSON, for the SQL to join on
        def zones_json = @zones_json ||= country_by_zone.to_json

        # Every zone name a browser may send, old ones too: Chrome still says Asia/Calcutta for India.
        # An old name is a link to today's zone (Asia/Kolkata) and takes its country: the link's target
        # where the zone files are symlinks (the server), else the zone with the same bytes, when only
        # one country's zones have them. Area/City names only: a browser doesn't send "Iceland" or "EET"
        def country_by_zone
          @country_by_zone ||= begin
            current = zone_tab || TZInfo::Country.all.each_with_object({}) do |country, map|
              country.zone_identifiers.each { |zone| map[zone] ||= country.code }
            end
            by_bytes = current.group_by { |zone, _| zone_digest(zone) }.except(nil).transform_values { it.map(&:last).uniq }
            TZInfo::Timezone.all_identifiers.each_with_object(current.dup) do |zone, map|
              next if map.key?(zone) || !zone.include?("/") || zone.start_with?("Etc/")

              codes = by_bytes[zone_digest(zone)]
              map[zone] = current[zone_link(zone)] || (codes.first if codes&.one?)
            end.merge(OLD_ZONES.transform_values { current[it] }) { |_, found, listed| found || listed }.compact.freeze
          end
        end

        def zoneinfo_dir = TZInfo::DataSource.get.try(:zoneinfo_dir)

        # zone.tab's one country for each zone. TZInfo reads zone1970.tab where it's there (the server),
        # which lists every country a zone covers, A to Z: America/Toronto is "CA,BS", not the Bahamas
        def zone_tab
          path = File.join(zoneinfo_dir.to_s, "zone.tab")
          return unless File.file?(path)

          File.foreach(path).each_with_object({}) do |line, map|
            code, _, zone = line.split("\t")
            map[zone.strip] ||= code if zone && !code.start_with?("#")
          end.presence
        end

        def zone_digest(zone)
          zoneinfo_dir && Digest::SHA256.file(File.join(zoneinfo_dir, zone)).hexdigest
        rescue SystemCallError
          nil
        end

        # The zone a symlinked name points to ("Asia/Rangoon" → "Asia/Yangon"), or nil
        def zone_link(zone)
          path = File.join(zoneinfo_dir.to_s, zone)
          return unless File.symlink?(path)

          File.expand_path(File.readlink(path), File.dirname(path)).delete_prefix("#{File.expand_path(zoneinfo_dir)}/")
        end
    end
  end
end
