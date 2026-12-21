# Recurring templates (PRD §5). Saving changes that touch existing unpaid bills shows a
# confirmation listing each bill before → after; deleting keeps every bill, unlinked.
class RecurringTemplatesController < ApplicationController
  include HouseholdScoped
  include InlinePaymentMethod
  before_action :set_template, except: %i[index new create]

  def index
    authorize RecurringTemplate
    @templates = Current.household.recurring_templates.includes(:category).order(:record_type, :title)
    @today = owner_today
  end

  def new
    authorize RecurringTemplate
    @template = Current.household.recurring_templates.new(currency: Current.household.default_currency,
      interval_months: 2, starts_on: Date.current, lead_days: 7)
    return redirect_to_already_recurring if already_recurring?
    @template.assign_attributes(RecurringTemplate.attributes_from(@from_record)) if @from_record
  end

  def create
    authorize RecurringTemplate
    # A second click on Make This Recurring (or Save) for a record that already repeats
    return redirect_to_already_recurring if already_recurring?
    @template = Current.household.recurring_templates.new(template_params)
    @new_payment_method = inline_payment_method(:recurring_template)
    return render(:new, status: :unprocessable_content) if inline_payment_method_invalid?(@new_payment_method, @template)

    RecurringTemplate.transaction do
      if @new_payment_method
        @new_payment_method.save! if @new_payment_method.new_record?
        @template.payment_method = @new_payment_method
      end
      @template.save!
      @result = Recurring::Generator.call(@template, today: owner_today)
    end
    notice = inline_payment_method_notice(t(".created", count: @result.created.size + @result.linked.size), @new_payment_method)
    redirect_to household_recurring_templates_path(Current.household), notice:
  rescue ActiveRecord::RecordInvalid
    render :new, status: :unprocessable_content
  end

  def edit
    authorize @template
  end

  def update
    authorize @template
    @submitted = template_params
    # A method typed in here is added before the bills are compared, so the confirmation can name it
    @new_payment_method = inline_payment_method(:recurring_template)
    if @new_payment_method
      @template.assign_attributes(@submitted)
      return render(:edit, status: :unprocessable_content) if inline_payment_method_invalid?(@new_payment_method, @template)

      added = @new_payment_method.new_record? && @new_payment_method.save!
      @submitted = @submitted.merge(payment_method_id: @new_payment_method.id)
    end
    @change = Recurring::TemplateChange.new(@template, @submitted, today: owner_today)
    return render(:edit, status: :unprocessable_content) unless @change.valid?
    return render(:confirm) if @change.changes.any? && params[:confirmed].blank?

    @change.apply!(user: Current.user)
    notice = t(".saved", count: @change.changes.size)
    notice = "#{notice}#{t("payment_methods.inline.added", name: @new_payment_method.label)}" if added
    redirect_to household_recurring_templates_path(Current.household), notice:
  end

  def destroy
    authorize @template
    @template.destroy!
    redirect_to household_recurring_templates_path(Current.household), notice: t(".deleted")
  end

  # Resolves "2 bills match this period": link one, or create a new bill for the period
  def link
    authorize @template
    period = @template.period_at(params.require(:period_index).to_i)
    if params[:record_id].present?
      Recurring::Generator.matching_bills(@template, period).find(params[:record_id]).update!(recurring_template: @template)
    else
      Recurring::Generator.new(@template, owner_today).create_bill(period)
    end
    redirect_to household_recurring_templates_path(Current.household), notice: t(".linked")
  end

  private

  # "Make this recurring" (?from_record=) for a record that is already a recurring bill: linked to a
  # template, or one with the same category, title and details exists
  def already_recurring?
    @from_record = Current.household.records.find_by(id: params[:from_record]) if params[:from_record]
    return false unless @from_record

    @from_record.recurring_template_id.present? || Current.household.recurring_templates.exists?(
      category_id: @from_record.category_id, title: @from_record.title, details: @from_record.details)
  end

  def redirect_to_already_recurring
    redirect_to household_recurring_templates_path(Current.household), alert: t("recurring_templates.new.already_recurring")
  end

  def set_template
    @template = Current.household.recurring_templates.find(params[:id])
  end

  def owner_today = Time.use_zone(Current.household.time_zone) { Date.current }

  def template_params
    own_payment_method(params.expect(recurring_template: %i[category_id title details currency default_amount amount_fixed interval_months
      anchor_month period_span_months starts_on due_day due_month_offset lead_days default_reminder_frequency payment_method_id]), @template&.payment_method_id_was)
  end
end
