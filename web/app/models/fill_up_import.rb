# Old fill-ups brought in from a Scooter Helper backup (Vehicles::ScooterHelper). While pending it is
# the preview: the vehicles and fill-ups as read, and the user's choices. Once imported it is what Undo
# takes back: its fill-ups, the vehicles it added, and what it changed (`before`: starting odometers,
# and fill-ups it replaced). Only the household's latest import can be undone, and not once one of its
# fill-ups was edited since
class FillUpImport < ApplicationRecord
  TTL = 1.hour

  belongs_to :household
  belongs_to :user, optional: true
  has_many :fill_ups, dependent: :nullify
  has_many :vehicles, dependent: :nullify

  scope :pending, -> { where(imported_at: nil).where(expires_at: Time.current..) }
  scope :imported, -> { where.not(imported_at: nil) }

  def undone? = undone_at.present?

  def latest? = household.fill_up_imports.imported.where(undone_at: nil).order(:imported_at).last == self

  def undoable? = imported_at.present? && !undone? && latest? && !edited_since?

  # One of its fill-ups (or one it replaced) was changed or deleted after the import
  def edited_since?
    ids = fill_ups.pluck(:id)
    return true if ids.size < imported_count
    household.fill_ups.where(id: ids + replaced_ids).where("updated_at > ?", imported_at + 1.second).exists?
  end

  def replaced_ids = before.fetch("fill_ups", {}).keys.map(&:to_i)

  # Takes the import back: its fill-ups and the vehicles it added go, the starting odometers and
  # replaced fill-ups come back as they were
  def undo!
    transaction do
      household.with_lock do
        FillUp.where(fill_up_import_id: id).delete_all
        before.fetch("fill_ups", {}).each { |id, attributes| household.fill_ups.find_by(id:)&.update_columns(attributes) }
        before.fetch("start_odometers", {}).each { |id, odometer| household.vehicles.find_by(id:)&.update_columns(start_odometer: odometer) }
        # A vehicle it added goes too, unless fill-ups were logged for it since
        vehicles.each { it.fill_ups.exists? ? it.update_columns(fill_up_import_id: nil) : it.destroy! }
        update!(undone_at: Time.current)
      end
    end
  end
end
