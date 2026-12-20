module Spendings
  # Find on the Spending tab: one person's own spending, by words and optional filters. Words alone look
  # in every spending since the first one. Each word must match one of: What for (note), Note (memo), the
  # kind's name, Paid with's name or last 4, or the amount (a number: 120 finds NT$120). Filters: a year,
  # a month (of that year, or of any year), a kind, a payment method, an amount from/to.
  class Search
    PER_PAGE = 20
    MAX_WORDS = 5

    Filters = Data.define(:year, :month, :kind_id, :payment_method_id, :min, :max) do
      def any? = to_h.values.any?
    end

    attr_reader :words, :filters, :shown

    def initialize(spendings, q:, filters:, shown: PER_PAGE)
      @all = spendings
      @words = q.to_s.split(/[[:space:]]+/).reject(&:empty?).uniq.first(MAX_WORDS)
      @filters = filters
      @shown = shown.to_i.clamp(PER_PAGE, 2_000)
    end

    # Nothing asked for yet (Find just opened): no list, only the box
    def asked? = words.any? || filters.any?

    def scope
      @scope ||= begin
        scope = @all.left_joins(:kind, :payment_method)
        words.each { |word| scope = scope.where(word_match(word)) }
        scope = scope.where("EXTRACT(YEAR FROM spendings.spent_on) = ?", filters.year) if filters.year
        scope = scope.where("EXTRACT(MONTH FROM spendings.spent_on) = ?", filters.month) if filters.month
        scope = scope.where(spending_kind_id: filters.kind_id) if filters.kind_id
        scope = scope.where(payment_method_id: filters.payment_method_id) if filters.payment_method_id
        scope = scope.where(amount: filters.min..) if filters.min
        scope = scope.where(amount: ..filters.max) if filters.max
        scope
      end
    end

    def count = @count ||= scope.count
    def total = @total ||= scope.sum(:amount)
    def average = count.zero? ? 0 : (total / count).round

    # The newest first, as many as shown so far
    def rows = @rows ||= scope.includes(:kind, :payment_method).newest_first.limit(shown).to_a
    def more = [ count - rows.size, 0 ].max

    # { 2019 => [count, total], … }, newest year first
    def by_year = @by_year ||= grouped("EXTRACT(YEAR FROM spendings.spent_on)::int")

    # { [2019, 9] => [count, total], … }, for the month lines in the list
    def by_month
      @by_month ||= scope.group(Arel.sql("EXTRACT(YEAR FROM spendings.spent_on)::int"), Arel.sql("EXTRACT(MONTH FROM spendings.spent_on)::int"))
        .pluck(Arel.sql("EXTRACT(YEAR FROM spendings.spent_on)::int"), Arel.sql("EXTRACT(MONTH FROM spendings.spent_on)::int"), Arel.sql("COUNT(*)"), Arel.sql("SUM(spendings.amount)"))
        .to_h { |y, m, c, s| [ [ y, m ], [ c, s ] ] }
    end

    # [[kind, count, total]], biggest first
    def by_kind = @by_kind ||= biggest_first(:spending_kind_id, SpendingKind)

    # [[payment method or nil, count, total]], biggest first
    def by_payment_method = @by_payment_method ||= biggest_first(:payment_method_id, PaymentMethod)

    # The first and last day found, for "Mar 2016 – Sep 2019"
    def span = @span ||= scope.pick(Arel.sql("MIN(spendings.spent_on)"), Arel.sql("MAX(spendings.spent_on)"))

    # The words as typed, for <mark>
    def number_word?(word) = !number(word).nil?
    def amount_matched?(amount) = words.any? { number(it) == amount }

    private
      def word_match(word)
        like = "%#{ActiveRecord::Base.sanitize_sql_like(word)}%"
        text = %w[spendings.note spendings.memo spending_kinds.name_zh spending_kinds.name_en payment_methods.name payment_methods.last4]
          .map { "#{it} ILIKE :like" }
        text << "spendings.amount = :amount" if (amount = number(word))
        ActiveRecord::Base.sanitize_sql_array([ "(#{text.join(' OR ')})", { like:, amount: } ])
      end

      # "120", "1,200", "NT$120" → 120; anything else nil
      def number(word)
        digits = word.delete(",").delete_prefix("NT$").delete_prefix("$")
        BigDecimal(digits) if digits.match?(/\A\d{1,7}(\.\d{1,2})?\z/)
      end

      def grouped(expression)
        scope.group(Arel.sql(expression)).order(Arel.sql("#{expression} DESC"))
          .pluck(Arel.sql(expression), Arel.sql("COUNT(*)"), Arel.sql("SUM(spendings.amount)"))
          .to_h { |key, c, s| [ key, [ c, s ] ] }
      end

      def biggest_first(column, model)
        attribute = Spending.arel_table[column]
        sums = scope.group(attribute).pluck(attribute, Arel.sql("COUNT(*)"), Arel.sql("SUM(spendings.amount)"))
        records = model.where(id: sums.map(&:first).compact).index_by(&:id)
        sums.map { |id, c, s| [ records[id], c, s ] }.sort_by { |_, c, s| [ -s, -c ] }
      end
  end
end
