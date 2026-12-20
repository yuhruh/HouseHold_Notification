# A household's Google Drive backup, connected by its owner (ADR 0006). The token only reaches files
# the app created (drive.file).
class DriveBackup < ApplicationRecord
  belongs_to :household
  belongs_to :connected_by, class_name: "User"
  has_many :files, class_name: "DriveBackupFile", dependent: :delete_all

  encrypts :refresh_token

  PROBLEMS = %w[reconnect storage_full failed].freeze
  # What a backup saves, each on its own how-often (ScheduleDriveBackupsJob runs every morning)
  PARTS = %w[bills spending vehicles].freeze
  # day: every morning · week: Sundays · month: the 1st · tap: only Back Up Now · off: not saved
  EVERY = %w[day week month tap off].freeze
  # A run that died with the server leaves running_since behind; this long after, it no longer counts
  STUCK_AFTER = 2.hours
  # Each restored photo touches the row, so this long without one means it stopped
  RESTORE_STUCK_AFTER = 15.minutes

  validates :problem, inclusion: { in: PROBLEMS }, allow_nil: true
  validates :bills_every, :spending_every, :vehicles_every, inclusion: { in: EVERY }
  validate :something_saved

  # Off until the Google client and the encryption keys are set (nothing shows in Ledger Settings)
  def self.available?
    [ ENV["GOOGLE_DRIVE_CLIENT_ID"], ENV["GOOGLE_DRIVE_CLIENT_SECRET"], ActiveRecord::Encryption.config.primary_key,
      ActiveRecord::Encryption.config.key_derivation_salt ].all?(&:present?)
  end

  def running? = running_since.present? && running_since > STUCK_AFTER.ago
  def restoring? = restore_state == "running" && updated_at > RESTORE_STUCK_AFTER.ago
  def found(folder_id) = found_backups.find { |backup| backup["folder_id"] == folder_id }
  def needs_reconnect? = problem == "reconnect"
  def folder_url = folder_id && "https://drive.google.com/drive/folders/#{folder_id}"

  def every(part) = public_send("#{part}_every")
  # What Back Up Now saves: everything not Off
  def parts_on = PARTS.reject { every(it) == "off" }
  # What the morning run on this date saves
  def parts_due(date) = PARTS.select { due?(every(it), date) }

  # The next morning this part is saved on its own, from the date given; nil for tap and off
  def next_on(part, from)
    return if %w[tap off].include?(every(part))
    (from..from + 31).find { due?(every(part), it) }
  end

  # The owner's own spending: nobody else's is ever backed up
  def spendings = household.spendings.where(user: connected_by)

  private

  def due?(every, date)
    case every
    when "day" then true
    when "week" then date.sunday?
    when "month" then date.day == 1
    else false
    end
  end

  def something_saved
    errors.add(:base, :nothing_saved) if parts_on.empty?
  end
end
