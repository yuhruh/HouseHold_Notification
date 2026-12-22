# Hourly: who has been seen today (Analytics::Warehouse.snapshot → fct_member_snapshot). sessions
# keep only each one's latest visit, so today has to be written down today; the last run is at 23:50.
class AnalyticsSnapshotJob < ApplicationJob
  queue_as :default

  def perform
    Analytics::Warehouse.snapshot
  end
end
