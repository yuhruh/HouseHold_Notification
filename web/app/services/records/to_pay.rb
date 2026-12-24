module Records
  # Bills › To Pay and Bills › Coming Up (PRD §6), in the viewer's local today.
  # To Pay: what needs doing now (overdue, due in the next 30 days, maintenance coming up, no due date);
  # its count is the red number on the Bills tabs. Coming Up: what isn't due yet: bills waiting for
  # their bill (`waiting`, on top: no amount, no due date), then soonest first unpaid bills due after the 30 days and each
  # recurring bill's next period the daily job hasn't created yet (`scheduled`). Nothing on Coming Up
  # is counted as to pay.
  # Auto-pay bills (Ledger settings › Auto-pay) need nothing from you until they're late: before their
  # due date they're on Coming Up ("Pays itself"), after it To Pay has one quiet line (`autopaying`)
  # while the company's paid notice is awaited. Late (a week past the usual day), it's Overdue again.
  class ToPay
    HORIZON = 30
    SECTIONS = %i[overdue soon maintenance no_due].freeze

    Scheduled = Data.define(:template, :period, :due_on, :creates_on) do
      # When it's due, or (a bill without a due day) when its period starts
      def date = due_on || Date.new(period.start_year, period.start_month, 1)
      # It joins To Pay once created and, with a due date, once that's within the 30 days
      def to_pay_on = due_on ? [ creates_on, due_on - HORIZON ].max : creates_on
    end

    attr_reader :today

    def initialize(household, today: Date.current)
      @household = household
      @today = today
    end

    def overdue = @overdue ||= unpaid.where(due_on: ...today).order(:due_on).reject { it.autopay_waiting?(today) }
    def soon = @soon ||= unpaid.where(due_on: today..(today + HORIZON), autopay: false).order(:due_on).to_a
    # Auto-pay bills past their due date, waiting for the paid notice (not counted as to pay)
    def autopaying = @autopaying ||= unpaid.where(autopay: true, due_on: ...today).order(:due_on).select { it.autopay_waiting?(today) }

    # Auto-pay bills the paid notice (or, with no notice, their due date) marked paid today or yesterday,
    # that `viewer` hasn't closed with ✕ Got It: [record, how, on], how being the sync ("gas", "taipower",
    # "water") or "due_date" and on the day it was marked. A bill someone marked paid by hand isn't here
    AUTOPAID_DAYS = 2
    AUTOPAID_ACTIONS = (Utilities::SyncSource::ALL.values.map { it.events[:paid] } + [ :autopay_paid ]).map(&:to_s).freeze

    def autopaid(viewer)
      @autopaid ||= {}
      @autopaid[viewer&.id] ||= begin
        records = @household.records.where(autopay: true, settled: true).where.not(id: viewer&.autopay_seen.to_a)
        events = RecordEvent.where(household_id: @household.id, record_id: records.select(:id), action: AUTOPAID_ACTIONS)
          .where(created_at: (today - (AUTOPAID_DAYS - 1)).in_time_zone.beginning_of_day..).order(:created_at)
        how = events.to_h { [ it.record_id, [ it.autopay_paid? ? "due_date" : Utilities::SyncSource.for_event(it.action).key.to_s, it.created_at.to_date ] ] }
        records.where(id: how.keys).includes(:category, payment_method: :user).order(:paid_on, :id).map { [ it, *how[it.id] ] }
      end
    end
    def maintenance = @maintenance ||= @household.records.where(next_due_on: ..(today + HORIZON)).includes(:category).order(:next_due_on).to_a
    def no_due = @no_due ||= unpaid.where(due_on: nil).where.not(id: waiting_scope.select(:id)).order(:period_year, :period_start_month).to_a

    # Bills with neither an amount nor a due date: the bill hasn't come in yet (the 台電 / 台水 email or
    # the gas sync fills in this same record, or someone types it in), so there's nothing to pay yet.
    # Made by the schedule or added by hand alike
    def waiting = @waiting ||= waiting_scope.order(:period_year, :period_start_month, :title).to_a

    def sections = SECTIONS.map { [ it, public_send(it) ] }
    def count = sections.sum { |_, list| list.size }

    # Unpaid bills due after the 30 days, and auto-pay bills not due yet (they pay themselves)
    def later = @later ||= unpaid.where(due_on: (today + HORIZON + 1)..).or(unpaid.where(autopay: true, due_on: today..)).order(:due_on).to_a

    def scheduled
      @scheduled ||= @household.recurring_templates.includes(:category).filter_map do |template|
        period = template.next_scheduled_period(today) or next
        Scheduled.new(template:, period:, due_on: template.due_on_for(period), creates_on: template.generation_date(period))
      end.sort_by(&:date)
    end

    # Coming Up: later bills and scheduled ones together, by the date they're due
    def coming_up = @coming_up ||= (later + scheduled).sort_by { [ date_of(it), it.is_a?(Scheduled) ? 1 : 0 ] }
    def coming_up_count = waiting.size + coming_up.size
    # The Coming Up item that joins To Pay first (To Pay's "Next up" line)
    def next_up = coming_up.select { joins_to_pay?(it) }.min_by { to_pay_on(it) }

    def date_of(item) = item.is_a?(Scheduled) ? item.date : item.due_on
    def to_pay_on(item) = item.is_a?(Scheduled) ? item.to_pay_on : item.due_on - HORIZON
    # The next item that joins To Pay (auto-pay bills don't: they pay themselves)
    def joins_to_pay?(item) = item.is_a?(Scheduled) ? !item.template.category&.autopay? : !item.autopay?

    # To Pay's summary line: the bills (not upkeep tasks), what's left on them by currency, and the
    # earliest due date
    def bills = @bills ||= (overdue + soon + no_due).reject(&:maintenance?)
    def outstanding = bills.filter_map { [ it.currency, it.amount_outstanding ] if it.amount_outstanding }
      .group_by(&:first).transform_values { it.sum(&:last) }
    def first_due = bills.filter_map(&:due_on).min

    # Where a waiting bill's amount usually comes from: the sync ref of the latest synced bill of the
    # same category and details, else of the same category (taipower:…, twwater:…, a gas account), or
    # nil when it's filled in by hand
    def waiting_source(record)
      @sources ||= @household.records.where(category_id: waiting.map(&:category_id)).where.not(external_ref: nil)
        .order(:period_year, :period_start_month).pluck(:category_id, :details, :external_ref)
        .each_with_object({}) { |(category, details, ref), h| h[[ category, details.to_s ]] = h[category] = ref }
      @sources[[ record.category_id, record.details.to_s ]] || @sources[record.category_id]
    end

    private

    def unpaid = @household.records.where(settled: false).includes(:category)
    def waiting_scope = unpaid.waiting_for_bill
  end
end
