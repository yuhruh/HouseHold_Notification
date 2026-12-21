# Every dashboard number and its drill-down come from here (PRD §8, Business rules), so a clicked
# value and the records listed under it can't disagree. Spend = amount_paid of records with a paid
# date. Mode "paid" counts the full amount in the month of paid_on; mode "period" splits it across
# the billing period with Spend::Allocator. TWD and USD are never added together. Year "all" (or
# nil) covers every year, and the monthly charts then have one bucket per year instead of per month.
# A card discount lowers spend (it's what you paid), but charts that compare bills (the utility trend,
# billing cycles, the box plot) use the bill: Amount Paid + Discount, so a discount isn't a cheap month.
# view: bills (bills only), mine (the person's own spending only) or both. With spending_user and view
# mine/both, that person's own spending is counted on the year card, the monthly bars and By Category:
# by its day (spent_on) in both modes, and only with All Types, since spending is no bill type (a type
# filter means bills). Other members' spending is never counted.
class DashboardQuery
  MODES = %w[paid period].freeze
  VIEWS = %w[bills mine both].freeze
  ALL = "all"
  UTILITIES = %w[水費 電費 瓦斯費].freeze
  BOX_MIN = 5

  # amount: the spend counted (Amount Paid, or its share of the month); bill: the same with the card
  # discount added back
  Piece = Data.define(:record, :year, :month, :amount, :bill)

  # By Payment Method: another member's methods are one slice, "Alex's methods" (PaymentMethod is each
  # member's own), with id "u<their user id>" for its drill-down
  OwnersMethods = Data.define(:id, :name)

  attr_reader :household, :mode, :year, :currency, :record_type, :spending_user, :view

  def initialize(household, mode: "paid", year:, currency:, record_type: nil, spending_user: nil, view: "bills")
    @household = household
    @spending_user = spending_user
    @view = VIEWS.include?(view.to_s) ? view.to_s : "bills"
    @mode = MODES.include?(mode.to_s) ? mode.to_s : "paid"
    @year = year.nil? || year.to_s == ALL ? nil : year.to_i
    @currency = Household::CURRENCIES.include?(currency) ? currency : household.default_currency
    @record_type = Category::RECORD_TYPES.value?(record_type) ? record_type : nil
  end

  def with(**changes)
    self.class.new(household, mode:, year:, currency:, record_type:, spending_user:, view:, **changes)
  end

  # The person's spending counts (My spending or Both, and no bill type filter)
  def spending? = spending_user.present? && view != "bills" && record_type.nil?

  # Bills count (Bills or Both; My spending with a bill type filter falls back to bills)
  def bills? = !(view == "mine" && spending?)

  # The person's own spending in the year (every year when all years), this currency
  def spending_rows
    return [] unless spending?
    @spending_rows ||= begin
      scope = household.spendings.of(spending_user).where(currency:).includes(:kind)
      scope = scope.where(spent_on: Date.new(year, 1, 1)..Date.new(year, 12, 31)) unless all_years?
      scope.to_a
    end
  end

  def spending_total = spending_rows.sum(&:amount)

  # One sum per chart bucket (month, or year when all years)
  def spending_by_bucket
    sums = spending_rows.group_by { |s| all_years? ? s.spent_on.year : s.spent_on.month }.transform_values { |list| list.sum(&:amount) }
    buckets.map { |b| sums[b] || 0 }
  end

  # [[kind, sum]], largest first
  def spending_by_kind
    spending_rows.group_by(&:kind).transform_values { |list| list.sum(&:amount) }.sort_by { |_, v| -v }
  end

  # The newest month with spending ("2026-12"), for links to the Spending tab
  def spending_last_month = spending_rows.map(&:spent_on).max&.strftime("%Y-%m")

  def all_years? = year.nil?

  # The year as a URL parameter ("all" for every year)
  def year_param = year || ALL

  # Chart buckets: months 1–12 of the year, or every year with spend when all years are shown
  def buckets = all_years? ? (all_pieces.map(&:year) + spending_rows.map { it.spent_on.year }).uniq.sort : (1..12).to_a

  # The pieces filter that selects one bucket
  def bucket_filter(bucket) = all_years? ? { year: bucket } : { month: bucket }

  # Spend pieces in the selected year (all years when nil), optionally narrowed (year, month,
  # record_type, category, payment method)
  def pieces(year: self.year, month: nil, category_id: nil, payment_method_id: nil, record_type: self.record_type)
    all_pieces.select do |p|
      (year.nil? || p.year == year.to_i) && (month.nil? || p.month == month.to_i) &&
        (record_type.nil? || p.record.record_type == record_type) &&
        (category_id.nil? || p.record.category_id == category_id.to_i) &&
        (payment_method_id.nil? || method_matches?(p.record.payment_method, payment_method_id.to_s))
    end
  end

  # basis: :amount (spend) or :bill (before card discounts)
  def total(basis: :amount, **filters) = pieces(**filters).sum(&basis)

  # Monthly (or yearly, for all years) spend stacked by type: {record_type => [one sum per bucket]}
  def monthly_by_type
    types = record_type ? [ record_type ] : Category::RECORD_TYPES.values
    types.index_with { |type| buckets.map { |b| total(**bucket_filter(b), record_type: type) } }
  end

  # The 水/電/瓦斯 categories that exist, in that order
  def utility_categories
    @utility_categories ||= household.categories.where(record_type: "expense", name_zh: UTILITIES).to_a.sort_by { |c| UTILITIES.index(c.name_zh) }
  end

  # Utility lines: {category => [one sum per bucket]} for the 水/電/瓦斯 categories that exist, by the
  # bill (before card discounts)
  def utility_trend
    utility_categories.index_with { |c| buckets.map { |b| total(basis: :bill, **bucket_filter(b), category_id: c.id, record_type: nil) } }
  end

  # The card discounts in each utility point: {category => [discount sum per bucket]}
  def utility_discounts
    utility_categories.index_with do |c|
      buckets.map { |b| pieces(**bucket_filter(b), category_id: c.id, record_type: nil).sum { |p| p.bill - p.amount } }
    end
  end

  Cycle = Data.define(:period, :amount, :records)

  # Bills by billing cycle for one category, every year, this currency: one Cycle per billing period
  # with its paid bills summed by the bill (Amount Paid + Discount, not split across months), oldest first. With gaps: true a
  # Cycle with no amount fills each run of months no bill covers, so the timeline shows it missing
  def cycles(category, gaps: false)
    list = household.records.where(currency:, category:).where.not(paid_on: nil).where.not(amount_paid: nil)
      .order(:period_year, :period_start_month, :id).group_by(&:period)
      .map { |period, records| Cycle.new(period:, amount: records.sum(&:amount_covered), records:) }
    return list unless gaps

    list.each_with_object([]) do |cycle, out|
      covered = out.filter_map { |c| month_index(c.period, :end) if c.amount }.max
      start = month_index(cycle.period, :start)
      if covered && start > covered + 1
        from, to = covered + 1, start - 1
        out << Cycle.new(period: Period.new(start_year: from / 12, start_month: from % 12 + 1, end_year: to / 12, end_month: to % 12 + 1), amount: nil, records: [])
      end
      out << cycle
    end
  end

  def by_category
    pieces.group_by { |p| p.record.category }.transform_values { |list| list.sum(&:amount) }.sort_by { |_, v| -v }
  end

  # Your methods one by one; each other member's together; nil for none
  def by_payment_method(viewer:)
    pieces.group_by { |p| method_group(p.record.payment_method, viewer) }.transform_values { |list| list.sum(&:amount) }.sort_by { |_, v| -v }
  end

  def method_group(method, viewer)
    return method if method.nil? || method.mine?(viewer)

    @owners_methods ||= {}
    @owners_methods[method.user_id] ||= begin
      name = method.label_for(viewer)
      owner = method.user && household.memberships.exists?(user_id: method.user_id) ? method.user : nil
      OwnersMethods.new(id: "u#{method.user_id}", name: owner ? I18n.t("payment_methods.someones_all", name: name_of(owner)) : name)
    end
  end

  def name_of(user) = user.display_name.presence || user.email_address.to_s.split("@").first

  # One point per record (the whole bill, Amount Paid + Discount, not split), per category, for records
  # counted this year
  def box_groups
    records = pieces.map(&:record).uniq
    records.group_by(&:category).sort_by { |c, _| [ c.record_type, c.position, c.id ] }.map do |category, list|
      values = list.map(&:amount_covered)
      stats = list.size >= BOX_MIN ? Stats.box(values) : nil
      outliers = stats ? list.select { |r| stats[:outliers].include?(r.amount_covered) } : list
      { category:, records: list.sort_by(&:amount_covered), stats:, outliers: }
    end
  end

  # Bills counted this year (same type filter) that had a card discount, newest payment first
  def discounted_records
    pieces.map(&:record).uniq.select(&:amount_discount).sort_by { |r| [ r.paid_on, r.id ] }.reverse
  end

  def years
    paid = household.records.where(currency:).where.not(paid_on: nil)
    spent = spending_user ? household.spendings.of(spending_user).where(currency:).distinct.pluck(Arel.sql("EXTRACT(YEAR FROM spent_on)::int")) : []
    ([ Date.current.year, year ].compact + paid.distinct.pluck(Arel.sql("EXTRACT(YEAR FROM paid_on)::int")) +
      paid.distinct.pluck(:period_year, :period_end_year).flatten + spent).uniq.sort.reverse
  end

  # Drill-down rows: each record with the amount it contributes under the same filters (basis: :bill
  # for a utility trend point)
  def drilldown(basis: :amount, **filters)
    pieces(**filters).group_by(&:record).map { |record, list| [ record, list.sum(&basis) ] }
      .sort_by { |record, _| [ record.paid_on, record.id ] }
  end

  private

  def month_index(period, side)
    side == :start ? period.start_year * 12 + period.start_month - 1 : period.end_year * 12 + period.end_month - 1
  end

  def all_pieces
    @all_pieces ||= paid_records.flat_map do |record|
      if mode == "paid"
        [ Piece.new(record:, year: record.paid_on.year, month: record.paid_on.month, amount: record.amount_paid.to_d, bill: record.amount_covered) ]
      else
        paid = Spend::Allocator.call(record.period, record.amount_paid, record.currency)
        bill = record.amount_discount ? Spend::Allocator.call(record.period, record.amount_covered, record.currency) : paid
        paid.zip(bill).map do |part, bill_part|
          Piece.new(record:, year: part.year, month: part.month, amount: part.amount, bill: bill_part.amount)
        end
      end
    end
  end

  # Records that touch the year by paid date or by billing period (hundreds of rows at most)
  def paid_records
    scope = household.records.where(currency:).where.not(paid_on: nil).where.not(amount_paid: nil)
      .includes(:category, :payment_method)
    if all_years?
      scope
    elsif mode == "paid"
      scope.where(paid_on: Date.new(year, 1, 1)..Date.new(year, 12, 31))
    else
      scope.overlapping(year * 12 + 1, year * 12 + 12)
    end
  end

  # "none", one method's id, or "u<id>": that member's methods (By Payment Method's slice for them)
  def method_matches?(method, id)
    return method.nil? if id == "none"
    return method&.user_id == id.delete_prefix("u").to_i if id.start_with?("u")

    method&.id == id.to_i
  end
end
