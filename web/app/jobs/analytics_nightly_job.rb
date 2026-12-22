# Daily, 04:15 Taipei (after the Sunday 04:00 backup starts): rebuilds the analytics fact tables for
# the last LATE_DAYS days up to yesterday (Analytics::Warehouse.build), so yesterday is complete and
# later changes to older days land too.
class AnalyticsNightlyJob < ApplicationJob
  queue_as :default

  def perform
    yesterday = Analytics::Warehouse.today - 1
    Analytics::Warehouse.build(yesterday - (Analytics::Warehouse::LATE_DAYS - 1), yesterday)
  end
end
