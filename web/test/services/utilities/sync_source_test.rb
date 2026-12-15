require "test_helper"

class Utilities::SyncSourceTest < ActiveSupport::TestCase
  test "each sync is found by the ref it writes and the Activity actions it logs" do
    Utilities::SyncSource::ALL.each_value do |source|
      ref = source.ref("01234567890", "2026-11")
      assert_equal source, Utilities::SyncSource.for_ref(ref)
      source.events.each_value do |action|
        assert_includes RecordEvent.actions.keys, action.to_s, "#{action} is a RecordEvent action"
        assert_equal source, Utilities::SyncSource.for_event(action)
      end
      [ source.synced_label, source.activity_label, source.waiting_label ].each do |key|
        %i[en zh-TW].each { |locale| assert I18n.exists?(key, locale), "#{key} in #{locale}" }
      end
    end
  end

  test "a ref or action no sync wrote belongs to none" do
    assert_nil Utilities::SyncSource.for_ref(nil)
    assert_nil Utilities::SyncSource.for_ref("other:123")
    assert_nil Utilities::SyncSource.for_event("marked_paid")
  end
end
