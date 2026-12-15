require "test_helper"

class RecordsHelperTest < ActionView::TestCase
  test "a synced bill names the company it came from" do
    I18n.with_locale(:"zh-TW") do
      assert_equal "由台電 Email 補上資料", record_sync_label(Record.new(external_ref: "taipower:01234567890:2026-10"))
      assert_equal "由台水 Email 同步", record_sync_label(Record.new(external_ref: "twwater:12345678901:2026-10"))
      assert_equal "由欣桃天然氣同步", record_sync_label(Record.new(external_ref: "shintao:1234567890:2026-10-15"))
    end
  end

  test "a date on To Pay and Coming Up is short, with the year only when it isn't this year" do
    today = Date.new(2026, 12, 15)
    I18n.with_locale(:en) do
      assert_equal "Dec 25", pending_day(Date.new(2026, 12, 25), today:)
      assert_equal "Jan 17, 2027", pending_day(Date.new(2027, 1, 17), today:)
    end
    I18n.with_locale(:"zh-TW") do
      assert_equal "12月25日", pending_day(Date.new(2026, 12, 25), today:)
      assert_equal "2027年1月17日", pending_day(Date.new(2027, 1, 17), today:)
    end
  end

  test "an Activity line with no person names the sync" do
    I18n.with_locale(:"zh-TW") do
      assert_equal "台水 Email", record_event_source(RecordEvent.new(action: "water_paid"))
      assert_equal "台電 Email", record_event_source(RecordEvent.new(action: "taipower_synced"))
      assert_equal "欣桃天然氣自動同步", record_event_source(RecordEvent.new(action: "gas_synced"))
      assert_nil record_event_source(RecordEvent.new(action: "updated"))
    end
  end
end
