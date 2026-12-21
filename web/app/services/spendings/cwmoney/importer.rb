module Spendings
  module Cwmoney
    # Carries out a SpendingImport's plan in one transaction, under the household's lock, planning again
    # inside it so a second click adds nothing twice (the rows now "already imported"). New kinds and
    # payment methods are made first and kept in `made` for Undo; then the spendings go in a thousand at
    # a time, each already checked by the reader (a day, an amount over 0 and under the limit). What it
    # was goes in the note (the sub-category, then CWMoney's remark), the rest in the memo: the remark
    # past the note's 60 characters, the e-invoice number and, for another currency, the original amount
    class Importer
      BATCH = 1_000

      def self.call(...) = new(...).call

      def initialize(import)
        @import = import
        @household = import.household
        @user = import.user
      end

      def call
        @household.with_lock do
          plan = Planner.new(@import)
          kinds = kinds_for(plan)
          methods = methods_for(plan)
          now = Time.current
          rows = plan.to_import.map { attributes_for(it.data, kinds, methods, now) }
          rows.each_slice(BATCH) { Spending.insert_all!(it) }
          @import.update!(imported_at: now, imported_count: rows.size, made: { "kinds" => @made_kinds, "payment_methods" => @made_methods })
          rows.size
        end
      end

      private

      # { CWMoney category id => SpendingKind }, making the new ones
      def kinds_for(plan)
        @made_kinds = []
        plan.kinds.to_h do |kind|
          target = plan.target_kind(kind.target) || begin
            mine = @household.spending_kinds.where(user: @user)
            mine.find_by(name_zh: kind.name) || SpendingKind.add(@user, @household, kind.name.first(20)).tap { it.save!; @made_kinds << it.id }
          end
          [ kind.id, target ]
        end
      end

      # { CWMoney account id => PaymentMethod or nil }, making the new ones
      def methods_for(plan)
        @made_methods = []
        plan.accounts.to_h do |account|
          target = case account.target
          when Planner::NONE then nil
          when Planner::NEW
            @household.payment_methods.of(@user).active.find_by(name: account.name.first(40)) ||
              @household.payment_methods.of(@user).create!(name: account.name.first(40), kind: kind_of(account.name)).tap { @made_methods << it.id }
          else plan.target_method(account.target)
          end
          [ account.id, target ]
        end
      end

      # A guess from the name, editable later in Settings › Payment Methods
      def kind_of(name)
        case name
        when /現金|cash/i then "cash"
        when /pay|錢包|悠遊|一卡通|wallet/i then "e_wallet"
        when /卡|card/i then "card"
        when /銀行|帳戶|bank/i then "bank"
        else "other"
        end
      end

      def attributes_for(row, kinds, methods, now)
        note = [ row["sub"], row["remark"] ].compact.join(" · ").squish
        rest = note.length > 60 ? note[60..].strip : nil
        memo = [
          rest,
          (I18n.t("spending_imports.memo.invoice", number: row["invoice"]) if row["invoice"]),
          (I18n.t("spending_imports.memo.converted", amount: row["original"], rate: row["rate"]) if row["rate"])
        ].compact.join("\n").first(Spending::MEMO_MAX).presence
        {
          household_id: @household.id, user_id: @user.id, spending_kind_id: kinds.fetch(row["kind"]).id,
          payment_method_id: methods[row["account"]]&.id, spent_on: row["date"], amount: row["amount"],
          currency: @household.default_currency, note: note.first(60).presence, memo:,
          spending_import_id: @import.id, source_key: row["key"], created_at: now, updated_at: now
        }
      end
    end
  end
end
