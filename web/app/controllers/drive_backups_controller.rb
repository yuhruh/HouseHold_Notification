# Ledger Settings → Google Drive Backup (owner only)
class DriveBackupsController < ApplicationController
  include HouseholdScoped
  include Reauthentication
  not_in_demo
  before_action { authorize Current.household, :manage? }
  before_action -> { head :not_found unless DriveBackup.available? }
  before_action -> { require_reauthentication("connect_drive_backup", return_to: backup_household_settings_path(Current.household)) }, only: :create

  # Hands over to Google; DriveBackupCallbacksController takes it from there
  def create
    state = SecureRandom.hex(24)
    session[:drive_oauth] = { "state" => state, "household_id" => Current.household.id }
    redirect_to DriveBackups::Oauth.authorization_url(redirect_uri: google_drive_callback_url, state:), allow_other_host: true, status: :see_other
  end

  def run
    backup = Current.household.drive_backup
    DriveBackupJob.perform_later(backup.id) if backup && !backup.running? && !backup.needs_reconnect?
    redirect_to backup_household_settings_path(Current.household), notice: t(".started")
  end

  # What to back up, and how often: each part's menu sends the form as soon as it changes
  def update
    backup = Current.household.drive_backup or return head(:not_found)
    settings = backup_household_settings_path(Current.household)
    if backup.update(params.expect(drive_backup: DriveBackup::PARTS.map { "#{it}_every" }))
      redirect_to settings, notice: t(".saved")
    else
      redirect_to settings, alert: t(".keep_one")
    end
  end

  def destroy
    DriveBackups::Disconnect.call(Current.household, actor: Current.user)
    redirect_to backup_household_settings_path(Current.household), notice: t(".disconnected")
  end

  private

  # Browsers can send Origin: null for this form (seen in Chrome after the Google redirect), which
  # Rails refuses outright. The form's CSRF token is still checked.
  def valid_request_origin? = request.origin == "null" || super
end
