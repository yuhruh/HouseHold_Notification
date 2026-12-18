# The in-app inbox (PRD → Data model)
class Notification < ApplicationRecord
  belongs_to :household
  belongs_to :user
  belongs_to :reminder_delivery, optional: true
  has_many :delivery_attempts, dependent: :delete_all

  scope :unread, -> { where(read_at: nil) }
  scope :seen, -> { where.not(read_at: nil) }
  # Not deleted from the inbox's Read card (deleted ones wait a day for Undo, then NotificationCleanupJob)
  scope :kept, -> { where(deleted_at: nil) }

  validates :kind, :title, presence: true
end
