module Autopay
  # Daily: an auto-pay bill whose kind has no company paid notice (no gas / electricity / water account
  # on for it, e.g. 中華電信) is marked paid on its due date: the amount due less any card discount, the
  # auto-pay card, and an "autopay_paid" activity line. Bills that wait for a notice are left to the sync;
  # a bill without an amount is left alone. Members who want it hear, as for a synced payment.
  class Settle
    def self.call(household, today: household.today) = new(household, today).call

    def initialize(household, today)
      @household, @today = household, today
    end

    def call
      records = @household.records.where(autopay: true, settled: false, due_on: ..@today).where.not(amount_required: nil)
        .where.not(record_type: "maintenance").includes(:category).reject { it.category.paid_notice? }
      paid = records.filter_map { settle(it) }
      NotifyBillsPaidJob.perform_later(@household.id, paid) if paid.any?
      paid
    end

    private

    def settle(record)
      Record.transaction do
        record.paid_on = record.due_on
        record.amount_paid = [ record.amount_required - record.amount_discount.to_d, 0 ].max
        record.payment_method ||= record.category.autopay_payment_method
        record.save!
        RecordEvent.log!(record, :autopay_paid, user: nil)
      end
      record.id
    rescue ActiveRecord::RecordInvalid, ActiveRecord::StaleObjectError => e
      Rails.error.report(e, context: { record_id: record.id })
      nil
    end
  end
end
