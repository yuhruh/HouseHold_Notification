module Autopay
  # Ledger settings › Auto-pay's list: each bill or tax category with how it comes in (a company sync, a
  # recurring bill, or bills entered by hand) and how often. Regular ones first (synced, recurring, or 2+
  # bills in the last 13 months, or already on auto-pay); the rest are folded under "Other categories"
  class Overview
    Row = Data.define(:category, :sync, :template, :recent, :regular) do
      def autopay? = category.autopay?
    end

    def initialize(household, today: household.today)
      @household, @today = household, today
    end

    def rows
      categories = @household.categories.active.where(record_type: %w[expense tax]).ordered.includes(:autopay_payment_method, :utility_accounts).to_a
      templates = @household.recurring_templates.where(category_id: categories.map(&:id)).order(:id).group_by(&:category_id)
      recent = @household.records.where(category_id: categories.map(&:id)).where("period_year * 12 + period_start_month >= ?", months_ago(13))
        .group(:category_id).count
      categories.map do |category|
        sync = category.utility_accounts.find(&:enabled)
        template = templates[category.id]&.first
        count = recent[category.id].to_i
        Row.new(category:, sync:, template:, recent: count, regular: category.autopay? || sync.present? || template.present? || count >= 2)
      end.sort_by { |row| row.regular ? 0 : 1 }
    end

    private

    def months_ago(n) = @today.year * 12 + @today.month - n
  end
end
