require "test_helper"

class RecordsHelperTest < ActionView::TestCase
  test "a synced bill names the company it came from" do
    I18n.with_locale(:"zh-TW") do
      assert_equal "由台電 Email 補上資料", record_sync_label(Record.new(external_ref: "taipower:01234567890:2026-10"))
      assert_equal "由台水 Email 同步", record_sync_label(Record.new(external_ref: "twwater:12345678901:2026-10"))
      assert_equal "由欣桃天然氣同步", record_sync_label(Record.new(external_ref: "shintao:1234567890:2026-10-15"))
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
