# What the 📊 Stats page shows (Admin::StatsController), read from the star schema only (the fct_ and
# dim_ tables Analytics::Warehouse builds), never from the app's own tables: so it shows counts and
# keys, no names, emails, amounts or words. Demo households and people are already left out there.
#
# The period runs up to yesterday, the last day the nightly build finished: the last 7 days, 30 days,
# 12 months, or everything since the first household. Bars are per day for 7 days, per week for 30
# and per month for 12 months and All. Each count is compared with the period of the same length
# just before (not for All). 12 months starts on the first of the month, so it has 12 bars.
module Analytics
  class Stats
    PERIODS = %w[7d 30d 12m all].freeze
    AREAS = %w[bills spending vehicles supplies].freeze
    FUNNEL = %i[visited saw_features tried_demo viewed_signup signed_up confirmed first_entry].freeze
    # The count, out of how many (nil: no total), and the period before (nil: none to compare)
    Tile = Data.define(:value, :total, :previous)

    attr_reader :period, :by, :from, :to

    def initialize(period = nil, by: nil)
      @period = period.to_s.presence_in(PERIODS) || "30d"
      @by = by == "household" ? "household" : "person"
      @to = Warehouse.today - 1
      @from = case @period
      when "7d" then @to - 6
      when "30d" then @to - 29
      when "12m" then (@to << 11).beginning_of_month
      else [ Warehouse.first_day, @to ].min
      end
    end

    def days = from..to

    def previous_days
      (from - days.count)..(from - 1) unless period == "all"
    end

    def bucket = { "7d" => :day, "30d" => :week }.fetch(period, :month)

    # Overview: the six numbers at the top
    def tiles
      @tiles ||= begin
        paid = FctHouseholdDay.where(date_key: keys).pick(Arel.sql("COALESCE(sum(bills_paid_on_time), 0)"), Arel.sql("COALESCE(sum(bills_paid_late), 0)"))
        sent = FctReminderDay.where(date_key: keys).pick(Arel.sql("COALESCE(sum(sent), 0)"), Arel.sql("COALESCE(sum(failed), 0)"))
        {
          households: Tile.new(active_households.size, DimHousehold.where(is_demo: false).count, previous { active_households(it).size }),
          people: Tile.new(active_people.size, DimUser.where(is_demo: false).count, previous { active_people(it).size }),
          visitors: Tile.new(visitors, nil, previous { visitors(it) }),
          signups: Tile.new(signups, nil, previous { signups(it) }),
          on_time: Tile.new(paid[0].to_i, paid.sum.to_i, nil),
          reminders: Tile.new(sent[0].to_i, sent.sum.to_i, nil)
        }
      end
    end

    # Households with something added, or a member signed in, in each day, week or month
    def active_households_by_bucket
      rows = FctHouseholdDay.where(date_key: keys).distinct.pluck(:date_key, :household_key) +
        FctMemberSnapshot.where(date_key: keys, was_active: true).distinct.pluck(:date_key, :household_key)
      count_by_bucket(rows)
    end

    # People who signed in or added something in each day, week or month: each person once, however
    # many households they're in (the line over the households' bars)
    def active_people_by_bucket
      rows = FctUserAreaDay.where(date_key: keys).distinct.pluck(:date_key, :user_key) +
        FctMemberSnapshot.where(date_key: keys, was_active: true).distinct.pluck(:date_key, :user_key)
      count_by_bucket(rows)
    end

    # All: people signed up so far, each day there was a new one (a step line from the first day)
    def growth
      counts = DimUser.where(is_demo: false).group(:signed_up_on).count
      total = counts.select { |day, _| day < from }.values.sum
      days.filter_map do |day|
        next unless counts[day] || day == from || day == to

        total += counts[day].to_i
        [ day, total ]
      end
    end

    # Features: each area, how many households used it, and its features (most used first)
    def areas
      uses = FctFeatureUse.where(date_key: keys).group(:feature_key)
        .pluck(:feature_key, Arel.sql("sum(uses)"), Arel.sql("count(DISTINCT household_key)")).to_h { [ it[0], it[1..] ] }
      households = FctFeatureUse.where(date_key: keys).joins("JOIN dim_feature f ON f.feature_key = fct_feature_use.feature_key")
        .group("f.area").distinct.count(:household_key)
      features = DimFeature.where(feature_key: Warehouse::FEATURES.keys).to_a
      AREAS.map do |area|
        rows = features.select { it.area == area }.map do |feature|
          count, homes = uses[feature.feature_key]
          { key: feature.feature_key, uses: count.to_i, households: homes.to_i, from_history: feature.from_history }
        end
        { area:, households: households[area].to_i, features: rows.sort_by { [ -it[:uses], it[:from_history] ? 0 : 1, it[:key] ] } }
      end
    end

    def total_households = tiles[:households].total

    # The first day features without a history were counted (FeatureUse), or nil before any
    def counting_since
      key = FctFeatureUse.joins("JOIN dim_feature f ON f.feature_key = fct_feature_use.feature_key").where(f: { from_history: false }).minimum(:date_key)
      key && date(key)
    end

    # Who uses which areas, by person or by household: each combination of areas with how many, most
    # areas first; :looked is those active who added nothing in any area
    def combinations
      column = by == "household" ? :household_key : :user_key
      areas_of = FctUserAreaDay.where(date_key: keys).distinct.pluck(column, :area)
        .group_by(&:first).transform_values { |rows| rows.map(&:last) }
      active = by == "household" ? active_households : active_people
      rows = areas_of.values.map { |used| AREAS.map { used.include?(it) } }.tally
        .sort_by { |used, count| [ -used.count(true), -count ] }
      { rows:, looked: (active - areas_of.keys).size,
        by_size: (1..AREAS.size).to_h { |size| [ size, rows.sum { |used, count| used.count(true) == size ? count : 0 } ] },
        per_area: AREAS.to_h { |area| [ area, areas_of.count { |_, used| used.include?(area) } ] } }
    end

    # Visitors: new visitors in each day, week or month, by the kind of place they came from
    # (moving between the site's own pages left out)
    def visitors_by_source
      rows = people_visits.where.not(source_key: "internal")
        .joins("JOIN dim_source s ON s.source_key = fct_page_visit.source_key")
        .group(:date_key, "s.kind").pluck(:date_key, "s.kind", Arel.sql("count(DISTINCT visitor_hash)"))
      kinds = rows.map { it[1] }.uniq.sort
      labels = buckets
      series = kinds.to_h do |kind|
        counts = Hash.new(0)
        rows.each { |key, k, n| counts[bucket_of(date(key))] += n if k == kind }
        [ kind, labels.map { counts[it] } ]
      end
      { labels:, series: }
    end

    # Each public page: views, visitors, how many started there, median seconds, and left within 10s
    def pages
      landed = journeys.group(:landing).count
      people_visits.group(:page).pluck(:page, Arel.sql("count(*)"),
        Arel.sql("count(DISTINCT (date_key, visitor_hash))"), Arel.sql("percentile_cont(0.5) WITHIN GROUP (ORDER BY seconds)"),
        Arel.sql("count(*) FILTER (WHERE seconds < 10)"), Arel.sql("count(seconds)"))
        .map { |page, views, people, median, quick, timed| { page:, views:, visitors: people, landed: landed[page].to_i, median: median&.round, quick:, timed: } }
        .sort_by { -it[:visitors] }
    end

    # How far new visitors got: each step of the ways to sign up that began in the period
    def funnel
      counts = journeys.pick(*FUNNEL.map { Arel.sql(step_sql(it)) })
      FUNNEL.zip(counts.map(&:to_i)).to_h
    end

    # How far new visitors got, by where they came from: All, then each place (a site's names counted as one,
    # Warehouse.place) with the most new visitors, then Other when there are more than PLACES_SHOWN.
    # Each row: { place:, kind:, steps: { visited: 5, saw_features: 2, … } }
    PLACES_SHOWN = 4

    def funnel_by_place
      kinds = DimSource.pluck(:source_key, :kind).to_h
      rows = journeys.group(:source_key).pluck(:source_key, *FUNNEL.map { Arel.sql(step_sql(it)) })
      places = rows.group_by { Warehouse.place(it[0]) }.map do |place, list|
        { place:, kind: kinds[list.first[0]] || Warehouse.source_kind(place), steps: FUNNEL.each_with_index.to_h { |step, i| [ step, list.sum { it[i + 1].to_i } ] } }
      end.sort_by { [ -it[:steps][:visited], -it[:steps][:signed_up], it[:place] ] }
      if places.size > PLACES_SHOWN
        rest = places.drop(PLACES_SHOWN - 1)
        places = places.first(PLACES_SHOWN - 1) << { place: "other", kind: "other", steps: FUNNEL.to_h { |step| [ step, rest.sum { it[:steps][step] } ] } }
      end
      all = { place: "all", kind: "all", steps: funnel }
      places.empty? ? [] : [ all, *places ]
    end

    # The latest sign-ups in the period: when, from where, which country, and the steps they took
    def recent_signups(limit = 10)
      FctSignupJourney.where(signed_up_date_key: keys).order(signed_up_date_key: :desc, id: :desc).limit(limit).map do |row|
        { signed_up_on: date(row.signed_up_date_key), first_seen_on: date(row.first_date_key), source: row.source_key,
          country: row.country_code, landing: row.landing, steps: FUNNEL.to_h { [ it, step?(row, it) ] } }
      end
    end

    # Bots in the period, counted like visitors (once a day each): ones that said so or faked a browser,
    # and pages that never reported back. Shown on their own, never as visitors
    def bots = FctPageVisit.where(date_key: keys, is_bot: true).pick(Arel.sql("count(DISTINCT (date_key, visitor_hash))")).to_i

    # The same, by why they were set aside (fct_page_visit.bot_reason): said, never_ran, untouched, and
    # "earlier" for rows built before the reason was kept. Biggest first, empty ones left out
    def bots_by_reason
      FctPageVisit.where(date_key: keys, is_bot: true).group(:bot_reason)
        .pluck(:bot_reason, Arel.sql("count(DISTINCT (date_key, visitor_hash))"))
        .map { [ it[0] || "earlier", it[1] ] }.sort_by { -it[1] }.to_h
    end

    # Countries: people (signed up so far and active in the period), and the period's visitors,
    # demo tries and sign-ups. nil is "unknown": a page that reported back without a time zone in a country
    def countries
      users = DimUser.where(is_demo: false).group(:country_code).count
      active = DimUser.where(is_demo: false, user_key: active_people).group(:country_code).count
      visitors = people_visits.group(:country_code).pluck(:country_code, Arel.sql("count(DISTINCT (date_key, visitor_hash))")).to_h
      tries = journeys.group(:country_code).pluck(:country_code, Arel.sql(step_sql(:tried_demo)), Arel.sql(step_sql(:signed_up)))
        .to_h { [ it[0], it[1..] ] }
      names = DimCountry.pluck(:country_code, :name).to_h
      (users.keys | visitors.keys | tries.keys).map do |code|
        { code:, name: names[code], users: users[code].to_i, active: active[code].to_i, visitors: visitors[code].to_i,
          tried_demo: tries.dig(code, 0).to_i, signed_up: tries.dig(code, 1).to_i }
      end.sort_by { [ it[:code] ? 0 : 1, -it[:users], -it[:visitors] ] }
    end

    def buckets = days.map { bucket_of(it) }.uniq

    private
      def keys(range = days) = Warehouse.date_key(range.first)..Warehouse.date_key(range.last)

      def date(key) = Date.strptime(key.to_s, "%Y%m%d")

      def previous
        yield previous_days if previous_days
      end

      def bucket_of(day)
        case bucket
        when :day then day
        when :week then day.beginning_of_week(:monday)
        else day.beginning_of_month
        end
      end

      def count_by_bucket(rows)
        sets = Hash.new { |hash, key| hash[key] = Set.new }
        rows.each { |key, member| sets[bucket_of(date(key))] << member }
        buckets.to_h { [ it, sets[it].size ] }
      end

      def active_households(range = days)
        @active_households ||= {}
        @active_households[range] ||= FctHouseholdDay.where(date_key: keys(range)).distinct.pluck(:household_key) |
          FctMemberSnapshot.where(date_key: keys(range), was_active: true).distinct.pluck(:household_key)
      end

      def active_people(range = days)
        @active_people ||= {}
        @active_people[range] ||= FctMemberSnapshot.where(date_key: keys(range), was_active: true).distinct.pluck(:user_key) |
          FctUserAreaDay.where(date_key: keys(range)).distinct.pluck(:user_key)
      end

      # A visitor counts once a day (visitor_hash changes every day)
      def visitors(range = days) = people_visits(range).pick(Arel.sql("count(DISTINCT (date_key, visitor_hash))")).to_i

      # Visits Stats counts: not a bot's, and the page reported back (fct_page_visit.is_bot)
      def people_visits(range = days) = FctPageVisit.where(date_key: keys(range), is_bot: false)

      def signups(range = days) = DimUser.where(is_demo: false, signed_up_on: range).count

      def journeys = FctSignupJourney.where(first_date_key: keys, is_bot: false)

      def step_sql(step)
        case step
        when :visited then "count(*)"
        when :signed_up then "count(*) FILTER (WHERE signed_up_date_key IS NOT NULL)"
        else "count(*) FILTER (WHERE #{step})"
        end
      end

      def step?(row, step)
        case step
        when :visited then true
        when :signed_up then row.signed_up_date_key.present?
        else row.public_send(step)
        end
      end
  end
end
