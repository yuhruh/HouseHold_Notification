# Your payment methods: CRUD + archive (PRD §4). Each member sees only the ones they added (PaymentMethod).
# Archived ones stay on old records but leave the form. Delete only for one never used (no bill, spending,
# fill-up, repeating bill or utility account has it); a used one says why on its row and offers Archive
# instead. Edit can give one to another member who adds methods (it then leaves your list)
class PaymentMethodsController < ApplicationController
  include HouseholdScoped
  before_action :set_payment_method, only: %i[edit update archive destroy]

  def index
    authorize PaymentMethod
    @payment_methods = mine.order(Arel.sql("archived_at IS NOT NULL"), :name)
    @picked_for_you = @payment_methods.count(&:auto_assigned)
    # The 🔒 line's example: another member by name ("a bill Sam paid shows 'Sam's method'"), none when alone
    other = Current.household.memberships.where.not(user_id: Current.user.id).includes(:user).map(&:user).min_by { helpers.member_name(it).downcase }
    @example_member = other && helpers.member_name(other)
    @uses = PaymentMethod.uses_by_id(Current.household, viewer: Current.user)
  end

  def new
    authorize PaymentMethod
    @payment_method = mine.new
  end

  def create
    authorize PaymentMethod
    @payment_method = mine.new(payment_method_params)
    if @payment_method.save
      redirect_to household_payment_methods_path(Current.household), notice: t(".created")
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
    authorize @payment_method
  end

  def update
    authorize @payment_method
    given = given_to
    if @payment_method.update(payment_method_params.merge(auto_assigned: false, **(given ? { user: given } : {})))
      notice = given ? t(".given", name: @payment_method.label, member: helpers.member_name(given)) : t(".saved")
      redirect_to household_payment_methods_path(Current.household), notice:
    else
      render :edit, status: :unprocessable_content
    end
  end

  # Toggles archived
  def archive
    authorize @payment_method
    @payment_method.update!(archived_at: @payment_method.archived_at ? nil : Time.current)
    redirect_to household_payment_methods_path(Current.household)
  end

  # Only one never used; used since the page was shown: nothing deleted, and it says so
  def destroy
    authorize @payment_method
    if @payment_method.destroy
      redirect_to household_payment_methods_path(Current.household), notice: t(".deleted", name: @payment_method.label), status: :see_other
    else
      redirect_to household_payment_methods_path(Current.household), alert: t(".in_use", name: @payment_method.label), status: :see_other
    end
  end

  # "These were picked for you" is right: the line goes
  def looks_right
    authorize PaymentMethod
    kept = mine.where(auto_assigned: true).update_all(auto_assigned: false)
    # A green ✓ line where the amber one was, this once (not the notice at the top)
    flash[:mine_kept] = kept if kept.positive?
    redirect_to household_payment_methods_path(Current.household), status: :see_other
  end

  # 從備註指定付款方式: one choice per payment keyword found in notes
  def from_notes
    authorize PaymentMethod
    @plan = PaymentMethods::FromNotes.new(Current.household, user: Current.user)
  end

  def assign_from_notes
    authorize PaymentMethod
    choices = params[:choices].respond_to?(:to_unsafe_h) ? params[:choices].to_unsafe_h.transform_values(&:to_s) : {}
    result = PaymentMethods::FromNotes.new(Current.household, user: Current.user).apply!(order: Array(params[:keywords]), choices:, user: Current.user)
    redirect_to household_payment_methods_path(Current.household), notice: t(".done", records: result[:records], methods: result[:methods])
  end

  private

  def mine = Current.household.payment_methods.of(Current.user)

  # Another member's method is not found, as if it weren't there
  def set_payment_method
    @payment_method = mine.find(params[:id])
  end

  # Edit's "Belongs to": another member who may add methods (owner or co-owner), or nil for you
  def given_to
    id = params.dig(:payment_method, :user_id).presence
    return if id.nil? || id.to_i == Current.user.id

    Current.household.memberships.where(role: %w[owner co_owner]).find_by(user_id: id)&.user
  end

  def payment_method_params = params.expect(payment_method: %i[name kind last4])
end
