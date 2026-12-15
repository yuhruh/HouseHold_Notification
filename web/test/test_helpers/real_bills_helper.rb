# A household's bills shaped the way real ones end up, not the way one code path makes them
# (made-up numbers): history imported from the sheet, bills added by hand, bills the 台電 / 台水 emails
# and the 欣桃天然氣 sync filled in, the next period's 水費/電費/瓦斯費 typed in ahead with nothing
# but their names (no amount, no due date, no schedule link), one recurring schedule, and a task.
# Rules should key on what a bill shows, not on how it was made: tests for Bills, To Pay and
# reminders seed this, as do screenshots meant to match the live app.
module RealBillsHelper
  def seed_real_bills(household, today:)
    Categories::Seed.call(household)
    category = ->(name) { household.categories.find_by!(name_zh: name) }
    bill = ->(name, period, **attrs) { household.records.create!(record_type: "expense", category: category[name], period: Period.parse(2026, period), **attrs) }
    paid = ->(amount, on) { { amount_required: amount, amount_paid: amount, paid_on: on, settled: true } }

    {
      imported: [ "水費", "電費", "瓦斯費" ].map do |name|
        bill.(name, "5月-6月", import_key: "sheet-#{name}-2026-05", imported_at: today - 120, **paid.(400, today - 150))
      end,
      water_paid: bill.("水費", "7月-8月", external_ref: Utilities::SyncSource[:water].ref("TEST00000001", "2026-08"), **paid.(612, today - 90)),
      gas: bill.("瓦斯費", "9月-10月", amount_required: 416, due_on: today + 6, external_ref: Utilities::SyncSource[:gas].ref("TEST0001", (today + 6).iso8601)),
      electricity: bill.("電費", "9月-10月", amount_required: 3257, due_on: today + 13, external_ref: Utilities::SyncSource[:taipower].ref("TEST00000001", "2026-10")),
      management: bill.("社區管理費", "11月", amount_required: 2000, due_on: today - 2, details: "自己記的"),
      waiting: [ "水費", "電費", "瓦斯費" ].map do |name|
        bill.(name, "11月-12月", details: name, reminder_frequency: "weekly", reminder_starts_on: today - 14)
      end,
      template: household.recurring_templates.create!(category: category["水費"], interval_months: 2, starts_on: today.next_month.beginning_of_month >> 1, lead_days: 7),
      task: household.records.create!(record_type: "maintenance", category: category["冷氣清洗"], period: Period.parse(2026, "12月"), details: "客廳",
                                      reminder_frequency: "weekly", reminder_starts_on: today - 14)
    }
  end
end
