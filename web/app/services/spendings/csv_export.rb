require "csv"

module Spendings
  # Spending › Export, and Find › Download these: one person's spending as a CSV, a row each, newest
  # first. Date, Amount, Currency, Kind, What for, Note, Paid with, headed in the reader's language. A BOM
  # leads, so Excel reads 中文 right; amounts are plain numbers, so a spreadsheet can add them up; a text
  # that starts like a formula (=, +, -, @) gets a ' so a spreadsheet shows it rather than runs it
  class CsvExport
    BOM = "\uFEFF".freeze
    FORMULA = /\A[=+\-@\t\r]/
    BATCH = 1_000

    # spendings: the scope to write; name: what the file is of ("2016-2026", "2025", "find-2026-12-20")
    def initialize(spendings, name:)
      @spendings = spendings
      @name = name
    end

    def to_csv
      BOM + CSV.generate do |csv|
        csv << %w[date amount currency kind note memo paid_with].map { I18n.t("spendings.export.columns.#{it}") }
        rows.each do |spending|
          csv << [ spending.spent_on.iso8601, amount(spending.amount), spending.currency, text(spending.kind&.name),
                   text(spending.note), text(spending.memo), text(spending.payment_method&.label_for(spending.user)) ]
        end
      end
    end

    def filename = "spending-#{@name}.csv"

    private
      def rows = @spendings.includes(:kind, :payment_method).reorder(spent_on: :desc, created_at: :desc, id: :desc)

      def amount(value) = value == value.to_i ? value.to_i : value.to_s("F")

      def text(value) = value.to_s.match?(FORMULA) ? "'#{value}" : value.presence
  end
end
