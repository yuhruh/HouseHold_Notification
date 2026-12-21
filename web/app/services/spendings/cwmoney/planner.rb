module Spendings
  module Cwmoney
    # What a pending SpendingImport would do, from the rows as read and the person's choices:
    # - each CWMoney category → one of the person's kinds (picked for them when a name matches) or a new
    #   kind of its name; each account → a payment method of the ledger (by name) or a new one, or none
    # - each spending: already imported (the same CWMoney record came in before: skipped, no question),
    #   maybe here (same day and amount as one the person has: left out unless ticked) or new
    class Planner
      Kind = Data.define(:id, :name, :count, :subs, :target, :default_target)
      Account = Data.define(:id, :name, :rate, :count, :target, :default_target)
      Row = Data.define(:data, :status, :existing) do
        def key = data["key"]
        def date = Date.iso8601(data["date"])
        def amount = BigDecimal(data["amount"])
      end
      NEW = "new"
      NONE = "none"
      ETAX = /\AETax|電子發票|載具/i

      attr_reader :import, :kinds, :accounts, :rows

      def initialize(import)
        @import = import
        @household = import.household
        @user = import.user
        choices = import.choices
        @kinds = import.kinds.map do |kind|
          default = my_kinds.find { same_name?(it.name_zh, kind["name"]) || same_name?(it.name_en, kind["name"]) }
          # E-invoices scanned in CWMoney have no category of their own: 其他 / Other, unless picked
          default ||= my_kinds.find { it.name_zh == "其他" } if kind["name"].match?(ETAX)
          default = default&.id&.to_s || NEW
          chosen = choices.dig("kinds", kind["id"]).to_s
          Kind.new(id: kind["id"], name: kind["name"], count: kind["count"], subs: kind["subs"] || [], default_target: default,
                   target: (chosen if chosen == NEW || target_kind(chosen)) || default)
        end
        @accounts = import.accounts.map do |account|
          default = methods.find { same_name?(it.name, account["name"]) || same_name?(it.label, account["name"]) }&.id&.to_s || NEW
          chosen = choices.dig("accounts", account["id"]).to_s
          Account.new(id: account["id"], name: account["name"], rate: account["rate"], count: account["count"], default_target: default,
                      target: (chosen if [ NEW, NONE ].include?(chosen) || target_method(chosen)) || default)
        end
        @rows = classify(import.rows)
      end

      def already = rows.select { it.status == :already }
      def maybe = rows.select { it.status == :maybe }
      # The new ones, and the possible repeats ticked to come in anyway
      def to_import = rows.select { it.status == :new || (it.status == :maybe && brought?(it)) }
      def brought?(row) = @import.choices.dig("maybe", row.key) == "1"

      def new_kinds = kinds.select { it.target == NEW }
      def new_methods = accounts.select { it.target == NEW }
      # Accounts in another currency: their spendings come in converted at the account's own rate
      def foreign_accounts = accounts.select { it.rate.present? && BigDecimal(it.rate) != 1 }

      def my_kinds = @my_kinds ||= @household.spending_kinds.where(user: @user).active.ordered.to_a
      def methods = @methods ||= @household.payment_methods.of(@user).active.order(:name).to_a
      def target_kind(id) = my_kinds.find { it.id.to_s == id.to_s }
      def target_method(id) = methods.find { it.id.to_s == id.to_s }
      def kind_for(id) = kinds.find { it.id == id }
      def account_for(id) = accounts.find { it.id == id }

      # The spending this import's earlier one brought in (for "already imported" and "see them")
      def mine = @household.spendings.of(@user)

      private

      def same_name?(a, b) = a.present? && b.present? && a.to_s.squish.casecmp?(b.to_s.squish)

      def classify(data)
        keys = mine.where.not(source_key: nil).where(source_key: data.map { it["key"] }).pluck(:source_key).to_set
        # Spending typed here (or from another app) on the same day for the same amount: one each, so two
        # lunches of NT$120 in the file only match two of yours
        typed = mine.where(source_key: nil).where(spent_on: data.map { it["date"] }.minmax.then { |a, b| a && (Date.iso8601(a)..Date.iso8601(b)) })
                    .includes(:kind, :payment_method).group_by { [ it.spent_on, it.amount.to_d ] }
        data.map do |row|
          next Row.new(data: row, status: :already, existing: nil) if keys.include?(row["key"])
          existing = typed[[ Date.iso8601(row["date"]), BigDecimal(row["amount"]) ]]&.shift
          Row.new(data: row, status: existing ? :maybe : :new, existing:)
        end
      end
    end
  end
end
