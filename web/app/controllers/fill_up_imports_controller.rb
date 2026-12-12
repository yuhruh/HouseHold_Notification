# Vehicles › Import old fill-ups, from a Scooter Helper backup: choose the file (new), it's read and
# kept as a preview for an hour (create), then 1 Vehicles: which of yours each old vehicle is (show,
# saved by update), 2 Check: repeats, top-ups, amounts and one question (show with step=check), and
# Import (commit). Only the latest import can be undone, and not once one of its fill-ups was edited.
class FillUpImportsController < ApplicationController
  include HouseholdScoped
  before_action { authorize FillUp, :import? }
  before_action :set_pending, only: %i[show update commit]

  def new
  end

  def create
    file = params[:file]
    return failed(:no_file) unless file.respond_to?(:path)
    return failed(:too_large) if file.size > Vehicles::ScooterHelper::Reader::MAX_BYTES

    result = Vehicles::ScooterHelper::Reader.call(file.path)
    import = Current.household.fill_up_imports.create!(
      user: Current.user, filename: file.original_filename.to_s.first(200), sha256: Digest::SHA256.file(file.path).hexdigest,
      old_vehicles: result.vehicles, rows: result.rows, service_count: result.service_count, expires_at: FillUpImport::TTL.from_now)
    redirect_to household_fill_up_import_path(Current.household, import)
  rescue Vehicles::ScooterHelper::Reader::Unreadable => e
    failed(e.reason)
  end

  def show
    @step = params[:step] == "check" ? "check" : "vehicles"
    @plan = Vehicles::ScooterHelper::Planner.new(@import)
  end

  # Step 1's choices: which vehicle each old one goes to
  def update
    @import.update!(choices: merged_choices)
    redirect_to household_fill_up_import_path(Current.household, @import, step: "check")
  end

  def commit
    @import.update!(choices: merged_choices)
    Vehicles::ScooterHelper::Importer.call(@import, user: Current.user)
    # Fill-ups says how many came in, on its ✓ line with Undo
    redirect_to household_vehicles_path(Current.household, view: "fill_ups", imported: @import.id)
  end

  def undo
    import = Current.household.fill_up_imports.imported.find(params[:id])
    return redirect_to(household_vehicles_path(Current.household, view: "fill_ups"), alert: t(".not_latest")) if import.undone? || !import.latest?
    return redirect_to(household_vehicles_path(Current.household, view: "fill_ups"), alert: t(".blocked")) if import.edited_since?

    import.undo!
    redirect_to household_vehicles_path(Current.household, view: "fill_ups"), notice: t(".done", count: import.imported_count)
  end

  private

  def set_pending
    @import = Current.household.fill_up_imports.pending.find_by(id: params[:id])
    redirect_to new_household_fill_up_import_path(Current.household), alert: t("fill_up_imports.expired") unless @import
  end

  def failed(reason)
    @reason = reason.to_s.presence_in(%w[no_file too_large not_sqlite not_backup too_many no_fill_ups]) || "not_backup"
    render :failed, status: :unprocessable_content
  end

  # Only what the preview offered is kept: an old vehicle's target, a fill-up's top-up switch, a near
  # one's or an out-of-order one's choice, and the discount's name
  def merged_choices
    plan = Vehicles::ScooterHelper::Planner.new(@import)
    given = params[:choices]
    choices = @import.choices.deep_dup
    return choices unless given.respond_to?(:dig)

    plan.vehicles.each do |old|
      target = given.dig(:vehicles, old.key).to_s
      (choices["vehicles"] ||= {})[old.key] = target if target == old.default_target || %w[new sold skip].include?(target) || plan.target_vehicle(target)
    end
    plan.rows.each do |row|
      id = row.id.to_s
      top_up = given.dig(:top_up, id).to_s
      (choices["top_up"] ||= {})[id] = top_up if %w[0 1].include?(top_up)
      near = given.dig(:near, id).to_s
      (choices["near"] ||= {})[id] = near if row.status == :near && %w[keep file both].include?(near)
      backwards = given.dig(:backwards, id).to_s
      (choices["backwards"] ||= {})[id] = backwards if row.status == :backwards && %w[import skip].include?(backwards)
    end
    choices["discount_kind"] = given[:discount_kind].to_s.squish.first(40) if given.key?(:discount_kind)
    choices
  end
end
