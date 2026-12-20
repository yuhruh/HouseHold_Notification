# Every morning (config/recurring.yml): each ledger backs up what's due today (DriveBackup#parts_due),
# by the date in Taiwan, when the schedule runs. Ledgers that lost Google access wait for Connect Again.
class ScheduleDriveBackupsJob < ApplicationJob
  queue_as :default

  def perform
    today = Time.current.in_time_zone("Asia/Taipei").to_date
    DriveBackup.where.not(problem: "reconnect").or(DriveBackup.where(problem: nil)).find_each do |backup|
      parts = backup.parts_due(today)
      DriveBackupJob.perform_later(backup.id, parts) if parts.any?
    end
  end
end
