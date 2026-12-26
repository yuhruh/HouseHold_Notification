# Household settings (PRD §14): everyone sees them, only the owner changes them. The settings page is the
# overview of every section (household_settings/_layout); General, Backup, Activity and Danger zone are
# sections of their own here
class HouseholdSettingsController < ApplicationController
  include HouseholdScoped

  def show
    authorize Current.household
  end

  # General's form: where the overview's General tile leads
  def general
    authorize Current.household, :show?
  end

  def activity
    authorize Current.household, :show?
    load_events
  end

  # Owner only, like the buttons on them
  def backup
    authorize Current.household, :manage?
    head :not_found unless DriveBackup.available?
  end

  def danger
    authorize Current.household, :manage?
  end

  def update
    authorize Current.household, :manage?
    if Current.household.update(params.expect(household: %i[name default_currency reminder_lead_days]))
      SecurityEvent.record!("household_updated", actor: Current.user, household: Current.household, changes: Current.household.saved_changes.except("updated_at").keys)
      redirect_to general_household_settings_path(Current.household), notice: t(".saved")
    else
      render :general, status: :unprocessable_content
    end
  end

  private
    def load_events
      @events = SecurityEvent.where(household_id: Current.household.id).order(created_at: :desc).limit(30).to_a
      @event_users = User.where(id: @events.flat_map { [ _1.actor_id, _1.user_id ] }.compact.uniq).index_by(&:id)
    end
end
