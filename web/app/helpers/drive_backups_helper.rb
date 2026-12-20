module DriveBackupsHelper
  ICONS = { "bills" => "icons/records.png", "spending" => "icons/spending.png", "vehicles" => "icons/hatchback.png" }.freeze

  # Ledger Settings › Backup: a row for each part, with how much there is and when it's next saved
  def drive_backup_parts(backup)
    household = backup.household
    DriveBackup::PARTS.map do |key|
      every = backup.every(key)
      { key:, every:, off: every == "off", icon: ICONS.fetch(key), name: t("household_settings.drive_backup.parts.#{key}"),
        detail: [ drive_backup_amount(backup, household, key), drive_backup_next(backup, key) ].join(" · ") }
    end
  end

  private

  def drive_backup_amount(backup, household, key)
    scope = "household_settings.drive_backup"
    case key
    when "bills"
      records = household.records
      photos = ActiveStorage::Attachment.where(record_type: "Record", record_id: records.select(:id), name: "photos").count
      t("#{scope}.list", first: t("#{scope}.bills_count", count: records.count), second: t("#{scope}.photos_count", count: photos))
    when "spending" then t("#{scope}.spending_detail", count: backup.spendings.count)
    when "vehicles"
      t("#{scope}.list", first: t("#{scope}.vehicles_count", count: household.vehicles.count), second: t("#{scope}.fill_ups_count", count: household.fill_ups.count))
    end
  end

  # The morning run is around 4:30 AM Taiwan time: before then, today's still to come
  def drive_backup_next(backup, key)
    scope = "household_settings.drive_backup"
    every = backup.every(key)
    return t("#{scope}.next_tap") if every == "tap"
    return t("#{scope}.next_off") if every == "off"

    now = Time.current.in_time_zone("Asia/Taipei")
    today = now.to_date
    date = backup.next_on(key, now.change(hour: 4, min: 30) > now ? today : today + 1)
    when_ = if date == today then t("#{scope}.today")
    elsif date == today + 1 then t("#{scope}.tomorrow")
    else l(date, format: :drive_backup_next)
    end
    t("#{scope}.next", date: when_)
  end
end
