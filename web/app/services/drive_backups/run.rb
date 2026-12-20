module DriveBackups
  # One backup of the parts asked for (DriveBackup::PARTS; Back Up Now asks for all that aren't Off):
  # bills: the CSV of every bill, then the photos Drive doesn't have yet; spending: the owner's own
  # spending (nobody else's); vehicles: Vehicles › Export's file of every vehicle, all dates. Each CSV
  # is replaced and renamed to the day's date each time. Files are never deleted from Drive. Each
  # uploaded photo is remembered as it goes, so a run that stops part way carries on from there next time.
  class Run
    TOP_FOLDER = "Household Tracker Backup".freeze
    BOM = "﻿".freeze # Excel reads the CSV as UTF-8 only with this

    def self.call(backup, parts: nil, client: Client.new(backup.refresh_token)) = new(backup, client, parts).call

    def initialize(backup, client, parts)
      @backup, @client = backup, client
      @household = backup.household
      @parts = (parts || backup.parts_on) & DriveBackup::PARTS
    end

    def call
      return if @parts.empty? || nothing_yet? || !claim

      begin
        prepare_folders
        back_up_bills if @parts.include?("bills")
        back_up_spending if @parts.include?("spending")
        back_up_vehicles if @parts.include?("vehicles")
        @backup.update!(last_backup_at: Time.current, problem: nil)
      ensure
        DriveBackup.where(id: @backup.id).update_all(running_since: nil)
      end
    end

    private

    # An empty ledger that hasn't backed up has nothing to save, and may be about to be restored
    def nothing_yet? = @backup.folder_id.nil? && @household.records.none? && @backup.spendings.none? && @household.vehicles.none?

    def claim
      @backup.with_lock do
        next false if @backup.running? || @backup.restoring?
        @backup.update!(running_since: Time.current)
      end
    end

    def records
      @records ||= @household.records.includes(photos_attachments: :blob).to_a
    end

    # A folder removed in Drive took its files with it, so everything goes up again
    def prepare_folders
      return if @backup.folder_id && @client.exists?(@backup.folder_id)

      @backup.files.delete_all
      top = @client.find_folder(TOP_FOLDER) || @client.create_folder(TOP_FOLDER)
      @backup.update!(folder_id: @client.create_folder(@household.name, parent: top), csv_file_id: nil, spending_file_id: nil,
                      vehicles_file_id: nil, folders: {})
    end

    def back_up_bills
      upload_csv(:csv_file_id, "bills", BOM + Records::CsvExport.new(records).to_csv)
      upload_photos
      @backup.update!(bills_count: records.size, photos_count: @backup.files.count)
    end

    # Headings in the owner's language, as their own Export would give them. None yet, no file.
    def back_up_spending
      spendings = @backup.spendings
      return if spendings.none? && @backup.spending_file_id.nil?

      csv = in_owners_language { Spendings::CsvExport.new(spendings, name: "backup").to_csv }
      upload_csv(:spending_file_id, "spending #{@backup.connected_by.display_name}".strip, csv)
      @backup.update!(spendings_count: spendings.count)
    end

    def back_up_vehicles
      return if @household.vehicles.none? && @backup.vehicles_file_id.nil?

      csv = in_owners_language { Vehicles::ExportChoice.new(@household, { dates: "all" }).export.to_csv }
      upload_csv(:vehicles_file_id, "vehicles", csv)
      @backup.update!(fill_ups_count: @household.fill_ups.count)
    end

    def in_owners_language(&) = I18n.with_locale(@backup.connected_by.locale.presence || I18n.default_locale, &)

    # "Our Home bills_20261220.csv": one file per part, replaced each time and renamed to the day's date
    def upload_csv(column, what, csv)
      io = StringIO.new(csv)
      name = "#{@household.name} #{what}_#{Time.current.in_time_zone(@household.time_zone).strftime("%Y%m%d")}.csv"
      id = @backup.public_send(column)
      if id && @client.exists?(id)
        @client.replace_file(id, name, io, content_type: "text/csv")
      else
        @backup.update!(column => @client.create_file(name, io, content_type: "text/csv", parent: @backup.folder_id))
      end
    end

    def upload_photos
      done = @backup.files.pluck(:blob_id).to_set
      records.each do |record|
        record.photos.each_with_index do |photo, index|
          next if done.include?(photo.blob_id)
          @backup.reload # raises when disconnected meanwhile, which ends the run
          upload(record, photo, index + 1)
        end
      end
    end

    def upload(record, photo, number)
      name = "#{record.period} #{record.title} #{record.import_key || Records::CsvExport.app_key(record)} #{number}.jpg"
      id = photo.blob.open { |file| @client.create_file(name, file, content_type: photo.blob.content_type, parent: year_folder(record.period_year)) }
      @backup.files.create!(blob_id: photo.blob_id, drive_file_id: id)
    rescue ActiveStorage::FileNotFoundError => e
      # One lost file mustn't stop every other photo being backed up
      Sentry.capture_exception(e)
    end

    # Saved as soon as they're made: the run reloads the backup before each upload
    def year_folder(year)
      @backup.folders[year.to_s] ||= @client.create_folder(year.to_s, parent: photos_folder)
      @backup.save!
      @backup.folders[year.to_s]
    end

    def photos_folder
      @backup.folders["photos"] ||= @client.create_folder("Photos", parent: @backup.folder_id)
    end
  end
end
