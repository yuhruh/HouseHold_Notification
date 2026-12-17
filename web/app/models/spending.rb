# Something one person paid for on a day (lunch, a haircut): no bill, no due date, no reminders. Only
# the person who added it sees it (Spending tab, SpendingPolicy). amount > 0, in the household's
# currency when it was added. note: what it was ("午餐 便當"), optional; the kind names it otherwise
class Spending < ApplicationRecord
  MAX_AMOUNT = 1_000_000

  belongs_to :household
  belongs_to :user
  belongs_to :kind, class_name: "SpendingKind", foreign_key: :spending_kind_id, inverse_of: :spendings
  belongs_to :payment_method, optional: true

  normalizes :note, with: ->(text) { text.to_s.squish.presence }

  validates :spent_on, presence: true
  validates :note, length: { maximum: 60 }
  validate :amount_more_than_zero, :own_kind_and_method

  before_validation { self.currency = household.default_currency if new_record? && household }

  scope :of, ->(user) { where(user:) }
  scope :newest_first, -> { order(spent_on: :desc, created_at: :desc, id: :desc) }

  # What the row says: the note, else the kind
  def label = note || kind&.name

  private
    # The same words the form shows under How much as you type (spending_form_controller)
    def amount_more_than_zero
      if amount.nil? then errors.add(:amount, :empty_amount)
      elsif amount.negative? then errors.add(:amount, :negative)
      elsif amount.zero? then errors.add(:amount, :empty_amount)
      elsif amount >= MAX_AMOUNT then errors.add(:amount, :too_large)
      end
    end

    def own_kind_and_method
      errors.add(:kind, :invalid) if kind && (kind.user_id != user_id || kind.household_id != household_id)
      errors.add(:payment_method, :invalid) if payment_method && payment_method.household_id != household_id
    end
end
