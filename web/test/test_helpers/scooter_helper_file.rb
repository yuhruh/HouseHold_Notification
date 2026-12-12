require "sqlite3"

# A made-up Scooter Helper (機車小幫手) backup, built at test time in the app's own layout (the real
# file has real plates and never enters the repo). A car, "Blue" (Toyota, ABC-1234), with 30 fill-ups
# from Jan 2025 every 3 weeks: mostly 390 km on about 30 L, three top-ups (200 km on 8 L, each followed
# by 190 km on 22 L), one paid NT$25 under price × litres (a coupon), one at 台塑 and one with float noise
# in its litres. An old scooter, "舊機車" (光陽, XYZ-987), with one fill-up in 2020. Three service records
module ScooterHelperFile
  SCHEMA = <<~SQL
    CREATE TABLE scooter_table(_id INTEGER PRIMARY KEY AUTOINCREMENT,scooter TEXT,brand TEXT,license TEXT,product_date TEXT,category TEXT,fuel_type TEXT,gas_station TEXT,selected TEXT);
    CREATE TABLE `fuel_table` (`_id` INTEGER PRIMARY KEY AUTOINCREMENT, `dollar` INTEGER, `km` FLOAT, `liter` FLOAT, `category` TEXT, `date` TEXT, `scooter` TEXT, `note` TEXT, `volume` FLOAT, `discount` FLOAT);
    CREATE TABLE maintain_table(_id INTEGER PRIMARY KEY AUTOINCREMENT,dollar INTEGER,category TEXT,km FLOAT,brand TEXT,date TEXT,reminder INTEGER,reminder_km FLOAT,scooter TEXT,note TEXT, category_uuid TEXT DEFAULT '');
  SQL
  TOP_UPS = [ 7, 15, 23 ].freeze
  COUPON = 12
  FPCC = 20
  NOISY = 5

  # [dollar, km, liter (price), category, date, scooter, note, volume (litres), discount]
  def backup_fill_ups
    odometer = 60_000
    date = Date.new(2025, 1, 4)
    rows = 30.times.map do |i|
      km, litres = if TOP_UPS.include?(i) then [ 200, "8.0" ]
      elsif TOP_UPS.include?(i - 1) then [ 190, "22.0" ]
      else [ 390, (BigDecimal("30") + (i % 3) * BigDecimal("0.5")).to_s("F") ]
      end
      odometer += km
      price = BigDecimal("30.5") - (i % 4) * BigDecimal("0.2")
      litres = BigDecimal(i == NOISY ? "30.53" : litres)
      paid = (litres * price).round - (litres * 1).round
      paid -= 25 if i == COUPON
      volume = i == NOISY ? 30.529999 : litres.to_f # the app stored floats
      [ paid, odometer.to_f, price.to_f, i == FPCC ? "95無鉛汽油(台塑)" : "95無鉛汽油", (date + (i * 21)).iso8601, "Blue", "", volume, 1.0 ]
    end
    rows << [ 82, 52_400.0, 20.5, "92無鉛汽油", "2020-03-28", "舊機車", "", 4.0, 0.0 ]
  end

  def scooter_helper_backup(fill_ups = backup_fill_ups, sql: nil)
    file = Tempfile.new("scooter-helper-")
    (@backup_files ||= []) << file
    db = SQLite3::Database.new(file.path)
    db.execute_batch(SCHEMA)
    insert = "INSERT INTO scooter_table(scooter,brand,license,product_date,category,fuel_type,gas_station,selected) VALUES (?,?,?,?,?,?,?,?)"
    db.execute(insert, [ "Blue", "Toyota", "ABC-1234", "2018-05-01", "ic_car", "95無鉛汽油", "cpc", "1" ])
    db.execute(insert, [ "舊機車", "光陽", "XYZ-987", "1999-03-01", "ic_scooter", "92無鉛汽油", "cpc", "0" ])
    fill_ups.each { db.execute("INSERT INTO fuel_table(dollar,km,liter,category,date,scooter,note,volume,discount) VALUES (?,?,?,?,?,?,?,?,?)", it) }
    3.times { db.execute("INSERT INTO maintain_table(dollar,category,km,date,scooter) VALUES (300,'oil',?,'2025-06-01','Blue')", [ 61_000.0 + it ]) }
    db.execute_batch(sql) if sql
    db.close
    file.path
  end

  def backup_upload(path = scooter_helper_backup, name: "scooter-helper-20261201-101010")
    Rack::Test::UploadedFile.new(path, "application/octet-stream", original_filename: name)
  end

  # A pending import of the file for this household, as the controller makes it
  def read_backup(household, user, path = scooter_helper_backup)
    result = Vehicles::ScooterHelper::Reader.call(path)
    household.fill_up_imports.create!(user:, filename: "backup", sha256: "x", old_vehicles: result.vehicles, rows: result.rows,
                                      service_count: result.service_count, expires_at: FillUpImport::TTL.from_now)
  end
end
