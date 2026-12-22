# The analytics star schema (dim_ and fct_ tables), filled by Analytics::Warehouse from db/analytics/*.sql.
#   bin/rails analytics:backfill                       # every day since the first household
#   bin/rails "analytics:build[2026-12-01,2026-12-21]" # some days again (default: yesterday)
#   bin/rails analytics:snapshot                       # who was seen today (AnalyticsSnapshotJob, hourly)
# Every run is safe to repeat: a day is deleted and written again in one transaction.
namespace :analytics do
  def analytics_report(counts, from, to)
    puts "analytics: built #{from} … #{to}"
    counts.each { |table, rows| puts format("  %-20s %d rows", table, rows) }
  end

  desc "Rebuild the analytics fact tables for some days (default: yesterday, Asia/Taipei)"
  task :build, %i[from to] => :environment do |_, args|
    from = args[:from].present? ? Date.parse(args[:from]) : Analytics::Warehouse.today - 1
    to = args[:to].present? ? Date.parse(args[:to]) : from
    analytics_report(Analytics::Warehouse.build(from, to), from, to)
  end

  desc "Rebuild the analytics fact tables for every day since the first household"
  task backfill: :environment do
    from, to = Analytics::Warehouse.first_day, Analytics::Warehouse.today
    analytics_report(Analytics::Warehouse.build(from, to), from, to)
  end

  desc "Record who was seen today (fct_member_snapshot); it can't be rebuilt later"
  task snapshot: :environment do
    day = Analytics::Warehouse.today
    counts = Analytics::Warehouse.snapshot(day)
    puts "analytics: members snapshot #{day} · #{counts[true].to_i} active, #{counts[false].to_i} not yet"
  end
end
