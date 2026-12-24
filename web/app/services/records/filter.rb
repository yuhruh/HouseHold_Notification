module Records
  # The records list (PRD §2): filters and the summary bar. Year/month select records whose billing
  # period overlaps; the summary sums the full Required / Paid / Outstanding of the rows shown, per
  # type and currency. Only `overdue` depends on today, bound as a parameter.
  class Filter
    # "outstanding" = the rows behind the summary's Outstanding column: not settled, with an amount due
    STATUSES = %w[unpaid partial overdue paid paid_auto outstanding].freeze
    CURRENCIES = %w[TWD USD].freeze
    # "required" / "paid" = the rows behind the summary's Required / Paid columns (an amount is set)
    AMOUNTS = %w[required paid].freeze
    # `from` (a record id) isn't a filter: it remembers the record page that opened the list (Past Records →
    # See All), so ‹ Back to Previous Page leads there, and travels with paging and filtering
    KEYS = %i[year month type category_id status payment_method_id currency amount q from].freeze
    # Rows per page: the presets, or a custom number up to MAX_PER_PAGE
    PER_PAGE = [ 10, 20, 50 ].freeze
    DEFAULT_PER_PAGE = 20
    MAX_PER_PAGE = 500

    Total = Data.define(:record_type, :currency, :required, :paid, :outstanding)

    attr_reader :params, :page, :per

    def initialize(household, params, today: Date.current)
      @household = household
      @params = params.to_h.symbolize_keys.slice(*KEYS).compact_blank
      @today = today
    end

    # Not fully paid first (unpaid, partial, overdue): earliest due date first, then those with no due
    # date, oldest billing period first. Then paid, newest billing period first
    UNPAID_ORDER = Arel.sql(<<~SQL.squish)
      CASE WHEN settled THEN NULL ELSE due_on END ASC NULLS LAST,
      CASE WHEN settled THEN NULL ELSE period_year END ASC,
      CASE WHEN settled THEN NULL ELSE period_start_month END ASC,
      CASE WHEN settled THEN NULL ELSE record_no END ASC
    SQL

    def records
      @records ||= scope.includes(:category, :payment_method)
        .order(settled: :asc).order(UNPAID_ORDER).order(period_year: :desc, period_start_month: :desc, record_no: :desc)
    end

    # One page of the list (page numbers past the end show the last page)
    def paginate(page:, per:)
      @per = per.to_i.between?(1, MAX_PER_PAGE) ? per.to_i : DEFAULT_PER_PAGE
      @page = page.to_i.clamp(1, pages)
      self
    end

    def page_records = records.limit(per).offset((page - 1) * per)
    def total = @total ||= scope.count
    def pages = [ (total + per - 1) / per, 1 ].max

    def summary
      scope.group(:record_type, :currency).order(:record_type, :currency).pluck(
        :record_type, :currency, Arel.sql("COALESCE(SUM(amount_required), 0)"), Arel.sql("COALESCE(SUM(amount_paid), 0)"),
        Arel.sql("COALESCE(SUM(CASE WHEN settled = false AND amount_required IS NOT NULL THEN amount_required - COALESCE(amount_paid, 0) - COALESCE(amount_discount, 0) ELSE 0 END), 0)")
      ).map { |row| Total.new(*row) }
    end

    # Overall totals per currency (TWD and USD are never added together)
    def totals
      summary.group_by(&:currency).map do |currency, rows|
        Total.new(nil, currency, rows.sum(&:required), rows.sum(&:paid), rows.sum(&:outstanding))
      end
    end

    def years
      ([ @today.year ] + @household.records.distinct.pluck(:period_year, :period_end_year).flatten).uniq.sort.reverse
    end

    def active? = params.except(:from).any?

    private

    def scope
      relation = @household.records
      if (year = params[:year].to_i).positive?
        month = params[:month].to_i
        relation = (1..12).cover?(month) ? relation.overlapping(year * 12 + month, year * 12 + month) : relation.overlapping(year * 12 + 1, year * 12 + 12)
      end
      relation = relation.where(record_type: params[:type]) if Category::RECORD_TYPES.value?(params[:type])
      relation = relation.where(category_id: params[:category_id]) if params[:category_id]
      relation = relation.where(payment_method_id: params[:payment_method_id]) if params[:payment_method_id]
      relation = relation.where(currency: params[:currency]) if CURRENCIES.include?(params[:currency])
      relation = with_status(relation, params[:status]) if STATUSES.include?(params[:status])
      relation = relation.where.not(amount_required: nil) if params[:amount] == "required"
      relation = relation.where("amount_paid > 0") if params[:amount] == "paid"
      if params[:q]
        like = "%#{ActiveRecord::Base.sanitize_sql_like(params[:q])}%"
        relation = relation.where("title ILIKE :like OR details ILIKE :like OR payment_note ILIKE :like", like:)
      end
      relation
    end

    def with_status(relation, status)
      return relation.where(settled: true) if status == "paid"
      return relation.where(settled: true, autopay: true) if status == "paid_auto"
      return relation.where(settled: false).where.not(amount_required: nil) if status == "outstanding"

      unsettled = relation.where(settled: false)
      # Auto-pay bills waiting for the paid notice aren't overdue (Record#status)
      if status == "overdue"
        overdue = unsettled.where(due_on: ...@today)
        waiting = overdue.where(autopay: true).includes(:category).select { it.autopay_waiting?(@today) }.map(&:id)
        return overdue.where.not(id: waiting)
      end

      not_overdue = unsettled.where("due_on IS NULL OR due_on >= ?", @today)
      partial = "paid_on IS NOT NULL AND amount_paid IS NOT NULL AND amount_required IS NOT NULL AND amount_paid + COALESCE(amount_discount, 0) < amount_required"
      status == "partial" ? not_overdue.where(partial) : not_overdue.where.not(partial)
    end
  end
end
