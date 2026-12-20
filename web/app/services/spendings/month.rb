module Spendings
  # One person's month on the Spending tab: each day's total (the calendar), the month by kind (the
  # bars), the month's total against the month before, and today's total. With a kind chosen, the days
  # count only that kind; the bars always show every kind.
  class Month
    attr_reader :month, :today, :kind, :rows

    def initialize(spendings, month:, today:, kind: nil)
      @month = month.beginning_of_month
      @today = today
      @kind = kind
      @rows = spendings.where(spent_on: range).includes(:kind, :payment_method).newest_first.to_a
      @today_total = range.cover?(today) ? nil : spendings.where(spent_on: today).sum(:amount)
      @last_total = spendings.where(spent_on: @month.prev_month.all_month).sum(:amount)
    end

    def range = month.all_month
    def days = range.to_a

    # The rows the calendar counts: all, or the chosen kind's
    def counted = kind ? rows.select { it.spending_kind_id == kind.id } : rows

    def day_totals = @day_totals ||= counted.group_by(&:spent_on).transform_values { |list| list.sum(&:amount) }
    def total = @total ||= rows.sum(&:amount)
    def kind_total = counted.sum(&:amount)
    def today_total = @today_total || rows.select { it.spent_on == today }.sum(&:amount)
    def change = total - @last_total
    def last_total = @last_total

    # The kinds spent on in each day, for its dots (in the kinds' order)
    def day_kinds = @day_kinds ||= rows.group_by(&:spent_on).transform_values { |list| list.map(&:kind).uniq.sort_by(&:position) }

    # [kind, total] for each kind spent on this month, biggest first
    def by_kind = @by_kind ||= rows.group_by(&:kind).map { |k, list| [ k, list.sum(&:amount) ] }.sort_by { |k, sum| [ -sum, k.position ] }

    # A day that stands out: more than 1.5 × the month's average per day spent on (the chosen kind's, with one)
    def big?(day)
      line = big_line
      line.present? && day_totals.fetch(day, 0) > line
    end

    # Where big starts, for the calendar's key: the days counted (big_line), and every kind (all_big_line).
    # nil with fewer than 2 days spent on
    def big_line = line_for(day_totals)
    def all_big_line = kind ? line_for(rows.group_by(&:spent_on).transform_values { |list| list.sum(&:amount) }) : big_line

    def rows_on(day) = rows.select { it.spent_on == day }
    def empty? = rows.empty?

    private

    def line_for(totals) = totals.size < 2 ? nil : 1.5 * totals.values.sum / totals.size
  end
end
