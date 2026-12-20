# My spending › Import from another app, from a CWMoney 記帳城市 backup: choose the file (new), it's read
# and kept as a preview for an hour (create), then 1 Kinds (which of yours each CWMoney category becomes),
# 2 Paid with (which payment method each account), 3 Check (what's already here, what may be, and what
# comes in), and Import (commit). The same file can't come in twice while its import stands; a newer
# backup brings only what's new. Only the person's latest import can be undone, and not once one of its
# spendings was edited. Everything here is the person's own, like the spending itself
class SpendingImportsController < ApplicationController
  include HouseholdScoped
  STEPS = %w[kinds accounts check].freeze

  before_action { authorize Spending, :create? }
  before_action :set_pending, only: %i[show update commit]

  def new
  end

  def create
    file = params[:file]
    return failed(:no_file) unless file.respond_to?(:path)
    return failed(:too_large) if file.size > Spendings::Cwmoney::Reader::MAX_BYTES

    sha256 = Digest::SHA256.file(file.path).hexdigest
    @earlier = mine.standing.find_by(sha256:)
    return render(:already, status: :unprocessable_content) if @earlier

    result = Spendings::Cwmoney::Reader.call(file.path, time_zone: Current.household.time_zone)
    import = mine.create!(household: Current.household, filename: file.original_filename.to_s.first(200), sha256:,
      kinds: result.kinds, accounts: result.accounts, rows: result.rows, skipped: result.skipped, expires_at: SpendingImport::TTL.from_now)
    redirect_to household_spending_import_path(Current.household, import)
  rescue Spendings::Cwmoney::Reader::Unreadable => e
    failed(e.reason)
  end

  def show
    @step = params[:step].to_s.presence_in(STEPS) || STEPS.first
    @plan = Spendings::Cwmoney::Planner.new(@import)
  end

  # A step's choices, then the next step
  def update
    @import.update!(choices: merged_choices)
    redirect_to household_spending_import_path(Current.household, @import, step: STEPS[STEPS.index(params[:step].to_s.presence_in(STEPS) || STEPS.first) + 1] || STEPS.last)
  end

  def commit
    @import.update!(choices: merged_choices)
    Spendings::Cwmoney::Importer.call(@import)
    first = @import.spendings.minimum(:spent_on)
    # My spending opens on the first month that came in, with its ✓ line and Undo
    redirect_to household_spendings_path(Current.household, imported: @import.id, month: first&.strftime("%Y-%m")), status: :see_other
  end

  def undo
    import = mine.imported.find(params[:id])
    back = household_spendings_path(Current.household)
    return redirect_to(back, alert: t(".not_latest")) if import.undone? || !import.latest?
    return redirect_to(back, alert: t(".blocked")) if import.edited_since?

    import.undo!
    redirect_to back, notice: t(".done", count: import.imported_count), status: :see_other
  end

  private

  def mine = Current.household.spending_imports.where(user: Current.user)

  def set_pending
    @import = mine.pending.find_by(id: params[:id])
    redirect_to new_household_spending_import_path(Current.household), alert: t("spending_imports.expired") unless @import
  end

  def failed(reason)
    @reason = reason.to_s.presence_in(%w[no_file too_large not_sqlite not_backup too_many no_spending]) || "not_backup"
    render :failed, status: :unprocessable_content
  end

  # Only what the preview offered is kept: a category's kind, an account's payment method, and the
  # possible repeats ticked to come in anyway
  def merged_choices
    plan = Spendings::Cwmoney::Planner.new(@import)
    given = params[:choices]
    choices = @import.choices.deep_dup
    return choices unless given.respond_to?(:dig)

    plan.kinds.each do |kind|
      target = given.dig(:kinds, kind.id).to_s
      (choices["kinds"] ||= {})[kind.id] = target if target == Spendings::Cwmoney::Planner::NEW || plan.target_kind(target)
    end
    plan.accounts.each do |account|
      target = given.dig(:accounts, account.id).to_s
      (choices["accounts"] ||= {})[account.id] = target if [ Spendings::Cwmoney::Planner::NEW, Spendings::Cwmoney::Planner::NONE ].include?(target) || plan.target_method(target)
    end
    if given.key?(:maybe)
      ticked = Array(given[:maybe]).map(&:to_s)
      choices["maybe"] = plan.maybe.to_h { [ it.key, ticked.include?(it.key) ? "1" : "0" ] }
    end
    choices
  end
end
