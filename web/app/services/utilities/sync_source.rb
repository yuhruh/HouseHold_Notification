module Utilities
  # The utility syncs in one place: the prefix each puts on the bills it creates or adopts
  # (external_ref "taipower:<電號>:2026-11"), the Activity actions it logs, and what a bill, its
  # Activity and Coming Up › Waiting For The Bill call it. A new sync is one more line here.
  module SyncSource
    Source = Data.define(:key, :ref_prefix, :events, :synced_label, :activity_label) do
      def ref(*parts) = [ ref_prefix, *parts ].join(":")
      def waiting_label = "pending.waiting.#{key}"
    end

    ALL = [
      Source.new(key: :taipower, ref_prefix: "taipower", events: { synced: :taipower_synced, paid: :taipower_paid }.freeze,
                 synced_label: "records.show.synced_taipower", activity_label: "records.show.auto_sync_taipower"),
      Source.new(key: :water, ref_prefix: "twwater", events: { synced: :water_synced, paid: :water_paid }.freeze,
                 synced_label: "records.show.synced_water", activity_label: "records.show.auto_sync_water"),
      Source.new(key: :gas, ref_prefix: "shintao", events: { synced: :gas_synced, paid: :gas_paid }.freeze,
                 synced_label: "records.show.synced", activity_label: "records.show.auto_sync")
    ].index_by(&:key).freeze

    def self.[](key) = ALL.fetch(key)

    # The sync that gave a bill this external_ref, or nil
    def self.for_ref(ref) = ALL.each_value.find { ref.to_s.start_with?("#{it.ref_prefix}:") }

    # The sync that logged this Activity action, or nil when a person did it
    def self.for_event(action) = ALL.each_value.find { it.events.value?(action.to_s.to_sym) }
  end
end
