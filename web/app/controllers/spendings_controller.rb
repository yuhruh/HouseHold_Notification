# Spending (the tab): what one person spent day to day (lunch, a haircut), only ever their own. The month
# as a calendar, each day with its total; under it (beside it on a computer) the chosen day's rows and the
# month by kind. ?month=2026-12 picks the month, ?day=2026-12-16 a day, ?kind=<id> shows only that kind
# on the calendar. ?find=1 opens Find in place of the calendar: q= words, and the optional filters in_year,
# in_month, kind_id, paid_with, min, max (Spendings::Search). Add / Edit is a short form: how much, what for, kind, day, paid with ("+ Add New…" adds
# a payment method to the ledger's Settings › Payment Methods with the save, as in Bills)
class SpendingsController < ApplicationController
  include HouseholdScoped
  include InlinePaymentMethod
  before_action :set_spending, only: %i[edit update destroy]

  def index
    authorize Spending
    SpendingKind.seed_for(Current.user, Current.household)
    today = Current.household.today
    @month_start = month_param || today.beginning_of_month
    @kind = kinds.find { it.id.to_s == params[:kind] }
    @today = today
    # The year dropdown: back to the person's first spending, forward to this year
    @first_day = mine.minimum(:spent_on)
    first = @first_day&.year || today.year
    @years = ([ today.year, @month_start.year ].max).downto([ first, @month_start.year ].min).to_a
    if params[:find].present?
      find_context
    else
      @month = Spendings::Month.new(mine, month: @month_start, today:, kind: @kind)
      @day = date_param(:day).then { it if it && @month.range.cover?(it) }
      @day ||= today if @month.range.cover?(today)
    end
    # Right after Import from another app: its ✓ line, with Undo
    @imported = Current.household.spending_imports.where(user: Current.user).imported.find_by(id: params[:imported]) if params[:imported].present?
  end

  def new
    authorize Spending
    SpendingKind.seed_for(Current.user, Current.household)
    day = date_param(:day)
    @spending = mine.new(spent_on: day && day <= Current.household.today ? day : Current.household.today, kind: kinds.first)
    form_context
  end

  def create
    authorize Spending
    @spending = mine.new(spending_params)
    @spending.household = Current.household
    if save_with_new_kind
      redirect_to month_path_for(@spending), status: :see_other,
        notice: inline_payment_method_notice(t(".saved", what: @spending.label, amount: helpers.money(@spending.amount, @spending.currency)), @new_payment_method)
    else
      form_context
      render :new, status: :unprocessable_content
    end
  end

  def edit
    authorize @spending
    form_context
  end

  def update
    authorize @spending
    @spending.assign_attributes(spending_params)
    if save_with_new_kind
      redirect_to month_path_for(@spending), notice: inline_payment_method_notice(t(".saved"), @new_payment_method), status: :see_other
    else
      form_context
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    authorize @spending
    @spending.destroy!
    redirect_to month_path_for(@spending), notice: t(".deleted"), status: :see_other
  end

  private
    # Only ever the person's own rows: another member's spending is never found (404)
    def mine = Current.household.spendings.of(Current.user)
    def kinds = @kinds ||= Current.household.spending_kinds.where(user: Current.user).active.ordered.to_a

    def set_spending = @spending = mine.find(params[:id])

    def spending_params
      params.expect(spending: %i[amount note memo spending_kind_id spent_on payment_method_id])
    end

    # "+ New kind" typed in: make it (or use the one of that name) and file the spending under it. A payment
    # method typed in under "+ Add New…" is saved with it (or the one of that name used), both or neither
    def save_with_new_kind
      @new_kind = params.dig(:spending, :new_kind).to_s.squish.presence
      @new_payment_method = inline_payment_method(:spending)
      if @new_payment_method&.new_record? && @new_payment_method.invalid?
        @spending.validate
        inline_payment_method_invalid?(@new_payment_method, @spending)
        return false
      end
      saved = Spending.transaction do
        if @new_payment_method
          @new_payment_method.save! if @new_payment_method.new_record?
          @spending.payment_method = @new_payment_method
        end
        if @new_kind
          kind = kinds.find { it.name_zh == @new_kind || it.name_en == @new_kind } || SpendingKind.add(Current.user, Current.household, @new_kind)
          unless kind.persisted? || kind.save
            # Errors added after the spending's own checks would be wiped by them, so stop here
            @spending.validate
            kind.errors.full_messages.each { @spending.errors.add(:kind, it) }
            raise ActiveRecord::Rollback
          end
          @spending.kind = kind
        end
        @spending.save || raise(ActiveRecord::Rollback)
      end
      @new_kind = nil if saved
      saved == true
    end

    def form_context
      @kinds = kinds
    end

    # Find: words and filters; the kinds and payment methods the filters offer are only ones you have used
    def find_context
      @find_kinds = Current.household.spending_kinds.where(user: Current.user).where(id: mine.select(:spending_kind_id)).ordered.to_a
      @find_methods = Current.household.payment_methods.where(id: mine.select(:payment_method_id)).order(:name).to_a
      @find_years = (@first_day&.year || @today.year).upto(@today.year).to_a.reverse
      filters = Spendings::Search::Filters.new(
        year: params[:in_year].to_s.then { it.to_i if it.match?(/\A\d{4}\z/) },
        month: params[:in_month].to_s.then { it.to_i if it.match?(/\A\d{1,2}\z/) && it.to_i.between?(1, 12) },
        kind_id: @find_kinds.find { it.id.to_s == params[:kind_id].to_s }&.id,
        payment_method_id: @find_methods.find { it.id.to_s == params[:paid_with].to_s }&.id,
        min: amount_param(:min), max: amount_param(:max))
      @search = Spendings::Search.new(mine, q: params[:q].to_s.first(100), filters:, shown: params[:shown] || Spendings::Search::PER_PAGE)
    end

    def amount_param(key)
      value = params[key].to_s.delete(",").strip
      BigDecimal(value) if value.match?(/\A\d{1,7}(\.\d{1,2})?\z/)
    end

    def month_path_for(spending)
      household_spendings_path(Current.household, month: spending.spent_on.strftime("%Y-%m"), day: spending.spent_on.iso8601)
    end

    # ?month=2018-11 (‹ › and links), or ?y=2018&m=11 from the month and year dropdowns
    def month_param
      year, month = params[:y].to_s, params[:m].to_s
      return Date.new(year.to_i, month.to_i, 1) if year.match?(/\A\d{4}\z/) && month.match?(/\A\d{1,2}\z/) && month.to_i.between?(1, 12)
      Date.strptime(params[:month].to_s, "%Y-%m") if params[:month].to_s.match?(/\A\d{4}-\d{2}\z/)
    rescue Date::Error
      nil
    end

    def date_param(key)
      Date.iso8601(params[key].to_s) if params[key].present?
    rescue Date::Error
      nil
    end
end
