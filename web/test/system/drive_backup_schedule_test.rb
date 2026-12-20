require "test_helper"

# Ledger Settings › Backup: Bills, My spending and Vehicles each with their own how-often, saved as
# soon as one is picked
class DriveBackupScheduleTest < ActionDispatch::SystemTestCase
  include VehicleTestHelper
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  SHOTS = ENV["BACKUP_SHOTS"]
  KEYS = { "GOOGLE_DRIVE_CLIENT_ID" => "client-id", "GOOGLE_DRIVE_CLIENT_SECRET" => "client-secret" }.freeze

  def shot(name) = (page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS)

  setup do
    page.current_window.resize_to(390, 844)
    @saved = ENV.to_h.slice(*KEYS.keys)
    KEYS.each { |key, value| ENV[key] = value }
    @home = households(:home)
    @alex = users(:alex)
    SpendingKind.seed_for(@alex, @home)
    @home.spendings.create!(user: @alex, kind: @home.spending_kinds.find_by!(user: @alex, name_zh: "餐飲"), spent_on: @home.today, amount: 120, note: "Lunch")
    car = make_vehicle(@home, nickname: "Family car")
    fill(car, (@home.today - 3).iso8601, 1_000, 30, 30.0)
    @backup = DriveBackup.create!(household: @home, connected_by: @alex, google_email: "alex@example.com", refresh_token: "token",
                                  folder_id: "abc", last_backup_at: 2.days.ago)
  end

  teardown { KEYS.each_key { |key| ENV[key] = @saved[key] } }

  def sign_in
    visit new_session_path
    find("input[type=email]").set("alex@example.com")
    find("input[type=password]").set("password123")
    find("form[action='#{session_path}'] [type=submit]", match: :first).click
    assert_no_selector "input[type=password]", wait: 10
  end

  test "picking a how-often saves it straight away, and the row says what's next" do
    sign_in
    visit backup_household_settings_path(@home)
    assert_text "What to back up, and how often"
    assert_selector "[data-drive-backup-part=spending]", text: "1 spending, only yours"
    shot "backup-phone"

    within("[data-drive-backup-part=spending]") { find("select").select("Every day") }
    assert_text "Saved."
    assert_selector "[data-drive-backup-part=spending]", text: /next: (today|tomorrow)/
    within("[data-drive-backup-part=vehicles]") { find("select").select("Off") }
    assert_selector "[data-drive-backup-part=vehicles]", text: "not backed up"
    assert_equal %w[week day off], @backup.reload.values_at(:bills_every, :spending_every, :vehicles_every)
    shot "backup-phone-changed"

    page.current_window.resize_to(1280, 900)
    visit backup_household_settings_path(@home)
    shot "backup-computer"
  end
end
