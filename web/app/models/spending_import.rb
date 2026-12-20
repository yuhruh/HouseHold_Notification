# One person's spending brought in from another app's backup (Spendings::Cwmoney). While pending it is
# the preview: the other app's categories, accounts and spendings as read, and the person's choices
# (which kind each category becomes, which payment method each account, which possible repeats to
# bring in anyway). Once imported it is what Undo takes back: its spendings, and the kinds and payment
# methods it added (`made`) that nothing else uses. Only the person's latest import can be undone, and
# not once one of its spendings was edited or deleted since. Its file's fingerprint (sha256) stops the
# same file coming in twice while the import stands
class SpendingImport < ApplicationRecord
  TTL = 1.hour
  SOURCES = { "cwmoney" => "CWMoney 記帳城市" }.freeze

  belongs_to :household
  belongs_to :user
  has_many :spendings, dependent: :nullify

  scope :pending, -> { where(imported_at: nil).where(expires_at: Time.current..) }
  scope :imported, -> { where.not(imported_at: nil) }
  scope :standing, -> { imported.where(undone_at: nil) }

  def source_name = SOURCES.fetch(source, source)

  def undone? = undone_at.present?

  def latest? = household.spending_imports.standing.where(user_id:).order(:imported_at).last == self

  def undoable? = imported_at.present? && !undone? && latest? && !edited_since?

  # One of its spendings was changed or deleted after the import
  def edited_since?
    return true if spendings.count < imported_count
    spendings.where("updated_at > ?", imported_at + 1.second).exists?
  end

  # Takes the import back: its spendings go, then the kinds and payment methods it added, unless
  # something else uses them by now
  def undo!
    transaction do
      household.with_lock do
        Spending.where(spending_import_id: id).delete_all
        household.spending_kinds.where(id: made.fetch("kinds", [])).find_each { it.destroy unless it.spendings.exists? }
        household.payment_methods.where(id: made.fetch("payment_methods", [])).find_each { it.destroy unless it.used? }
        update!(undone_at: Time.current)
      end
    end
  end
end
