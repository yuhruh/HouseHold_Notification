require "test_helper"

class DriveBackups::RunTest < ActiveSupport::TestCase
  setup do
    @home = households(:home)
    Categories::Seed.call(@home)
    @water = @home.categories.find_by!(name_zh: "水費")
    @bill = @home.records.create!(record_type: "expense", category: @water, period: Period.parse(2026, "9月"), amount_required: 600, title: "Water")
    @bill.photos.attach(io: StringIO.new("jpeg-1"), filename: "a.jpg", content_type: "image/jpeg")
    @backup = DriveBackup.create!(household: @home, connected_by: users(:alex), google_email: "alex@example.com", refresh_token: "token")
    @drive = FakeDrive.new
  end

  def run_backup = DriveBackups::Run.call(@backup, client: @drive)

  test "saves the CSV and photos into the ledger's folder, sorted by year" do
    run_backup
    csv = @drive.named(/bills_\d{8}\.csv\z/).sole
    assert csv[:body].start_with?("\uFEFF"), "Excel needs the BOM"
    assert_includes csv[:body], "app-#{@bill.record_no}"
    assert_equal [ "Household Tracker Backup", @home.name ], @drive.path_of(csv[:parent])
    photo = @drive.named(/\.jpg\z/).sole
    assert_equal "jpeg-1", photo[:body]
    assert_includes photo[:name], "Water"
    assert_equal [ "Household Tracker Backup", @home.name, "Photos", "2026" ], @drive.path_of(photo[:parent])
    @backup.reload
    assert_equal [ 1, 1 ], [ @backup.bills_count, @backup.photos_count ]
    assert_not_nil @backup.last_backup_at
    assert_nil @backup.running_since
  end

  test "the next run replaces the CSV and uploads only new photos, and deleted bills stay in Drive" do
    run_backup
    @bill.photos.attach(io: StringIO.new("jpeg-2"), filename: "b.jpg", content_type: "image/jpeg")
    @home.records.create!(record_type: "expense", category: @water, period: Period.parse(2026, "10月"), amount_required: 700, title: "Later")
    run_backup
    assert_equal 1, @drive.named(/bills_\d{8}\.csv\z/).size
    assert_includes @drive.named(/bills_\d{8}\.csv\z/).sole[:body], "Later"
    assert_equal 2, @drive.named(/\.jpg\z/).size

    ActiveStorage::Attachment.where(record_id: @bill.id, record_type: "Record").delete_all
    assert_no_changes -> { @drive.files.size } do run_backup end
  end

  test "the CSV is named with the owner's local date, and renamed by the next run" do
    travel_to Time.utc(2026, 10, 31, 20) do run_backup end # already Nov 1 in Taiwan
    assert_equal "#{@home.name} bills_20261101.csv", @drive.named(/\.csv\z/).sole[:name]
    travel_to Time.utc(2026, 11, 8, 20) do run_backup end
    assert_equal "#{@home.name} bills_20261109.csv", @drive.named(/\.csv\z/).sole[:name]
  end

  test "photos from the same year share one folder, also in a later run" do
    @bill.photos.attach(io: StringIO.new("jpeg-2"), filename: "b.jpg", content_type: "image/jpeg")
    other = @home.records.create!(record_type: "expense", category: @water, period: Period.parse(2026, "10月"), amount_required: 1, title: "Same year")
    other.photos.attach(io: StringIO.new("jpeg-3"), filename: "c.jpg", content_type: "image/jpeg")
    run_backup
    assert_equal 3, @drive.named(/\.jpg\z/).size
    assert_equal 1, @drive.folders.values.count { |folder| folder[:name] == "2026" }

    other.photos.attach(io: StringIO.new("jpeg-4"), filename: "d.jpg", content_type: "image/jpeg")
    run_backup
    assert_equal 1, @drive.folders.values.count { |folder| folder[:name] == "2026" }
    assert_equal 1, @drive.named(/\.jpg\z/).map { |file| file[:parent] }.uniq.size
  end

  test "a folder removed in Drive is made again, with everything uploaded again" do
    run_backup
    @drive.gone << @backup.reload.folder_id
    @drive.folders.delete_if { |_, folder| folder[:name] == "Photos" }
    run_backup
    assert_equal 2, @drive.named(/\.jpg\z/).size
    assert_equal 1, @backup.reload.files.count
  end

  test "stops part way without losing what's done and frees the run" do
    second = @home.records.create!(record_type: "expense", category: @water, period: Period.parse(2025, "1月"), amount_required: 1, title: "Second")
    second.photos.attach(io: StringIO.new("x"), filename: "c.jpg", content_type: "image/jpeg")
    uploads = 0
    drive = @drive
    original = drive.method(:create_file)
    drive.define_singleton_method(:create_file) do |name, io, **options|
      next original.call(name, io, **options) if name.end_with?(".csv")
      raise DriveBackups::Client::StorageFull if (uploads += 1) > 1
      original.call(name, io, **options)
    end
    assert_raises(DriveBackups::Client::StorageFull) { run_backup }
    assert_equal 1, @backup.reload.files.count
    assert_nil @backup.running_since
  end

  test "a run already going is left alone, unless it died long ago" do
    @backup.update!(running_since: 5.minutes.ago)
    run_backup
    assert_empty @drive.files
    @backup.update!(running_since: 3.hours.ago)
    run_backup
    assert_not_empty @drive.files
  end

  test "My spending saves only the owner's own spending, in the owner's language, beside the bills" do
    users(:alex).update!(locale: "en")
    SpendingKind.seed_for(users(:alex), @home)
    @home.spendings.create!(user: users(:alex), kind: @home.spending_kinds.find_by!(user: users(:alex), name_zh: "餐飲"),
                            spent_on: Date.new(2026, 12, 1), amount: 180, note: "Noodles")
    sam = users(:google_only)
    SpendingKind.seed_for(sam, @home)
    @home.spendings.create!(user: sam, kind: @home.spending_kinds.find_by!(user: sam, name_zh: "餐飲"), spent_on: Date.new(2026, 12, 1),
                            amount: 999, note: "Sam's")
    run_backup
    csv = @drive.named(/ spending .*_\d{8}\.csv\z/).sole
    assert_includes csv[:name], users(:alex).display_name
    assert csv[:body].start_with?("\uFEFF")
    assert_includes csv[:body], "Noodles"
    assert_includes csv[:body], "Date"
    assert_not_includes csv[:body], "Sam's"
    assert_equal [ "Household Tracker Backup", @home.name ], @drive.path_of(csv[:parent])
    assert_equal 1, @backup.reload.spendings_count
  end

  test "Vehicles saves every vehicle and fill-up, and is replaced by the next run" do
    car = make_vehicle(@home, nickname: "Family car")
    fill(car, "2026-12-01", 1_000, 30, 30.0)
    run_backup
    csv = @drive.named(/ vehicles_\d{8}\.csv\z/).sole
    assert_includes csv[:body], "Family car"
    fill(car, "2026-12-10", 1_400, 32, 31.0)
    run_backup
    assert_equal 1, @drive.named(/ vehicles_\d{8}\.csv\z/).size
    assert_equal 2, @backup.reload.fill_ups_count
  end

  test "only the parts asked for are saved; Off parts aren't, and nothing is made for an empty part" do
    car = make_vehicle(@home, nickname: "Family car")
    fill(car, "2026-12-01", 1_000, 30, 30.0)
    DriveBackups::Run.call(@backup, parts: %w[vehicles], client: @drive)
    assert_empty @drive.named(/bills_/)
    assert_equal 1, @drive.named(/vehicles_/).size

    @backup.update!(vehicles_every: "off")
    run_backup
    assert_equal 1, @drive.named(/bills_/).size
    assert_empty @drive.named(/ spending/), "no spending yet, so no file"
  end
end
