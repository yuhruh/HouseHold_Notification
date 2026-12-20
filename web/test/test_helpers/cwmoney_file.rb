require "sqlite3"

# A made-up CWMoney (記帳城市) backup, built at test time in the app's own layout (the real file holds a
# person's spending and never enters the repo). Categories 餐飲 (matches the default kind), 交通 (also a
# default) and 寵物 (new); ETax barcode import. Accounts 現金, 測試卡 and 外幣帳戶 (rate 22.5, another
# currency). Ten spendings in Jan 2026, one income, one with nothing paid
module CwmoneyFile
  SCHEMA = <<~SQL
    CREATE TABLE kind_table(_id INTEGER PRIMARY KEY AUTOINCREMENT, kindtext TEXT, sort INTEGER, kindcolor TEXT);
    CREATE TABLE kinds_table(_id INTEGER PRIMARY KEY AUTOINCREMENT, kindid INTEGER, kindstext TEXT, sort INTEGER);
    CREATE TABLE acc_table(_id INTEGER PRIMARY KEY AUTOINCREMENT, acctext TEXT, accrate TEXT, accinit TEXT, accsort INTEGER);
    CREATE TABLE rec_table(_id INTEGER PRIMARY KEY AUTOINCREMENT, i_money TEXT, i_date INTEGER, i_kind INTEGER, i_kinds INTEGER,
      i_account INTEGER, i_remark TEXT, i_item INTEGER, i_create INTEGER, i_type TEXT, i_photo TEXT, i_invoice TEXT, i_rate TEXT);
  SQL
  KINDS = [ "餐飲", "交通", "寵物", "ETax barcode import" ].freeze
  SUBS = [ [ 1, "午餐" ], [ 1, "晚餐" ], [ 2, "加油" ], [ 3, "飼料" ] ].freeze
  ACCOUNTS = [ [ "現金", "1" ], [ "測試卡", "1" ], [ "外幣帳戶", "22.5" ] ].freeze

  # Midnight in Taipei, as CWMoney stores the day
  def cwm_day(date) = Time.find_zone("Asia/Taipei").local(date.year, date.month, date.day).to_i

  # [money, date, kind, sub, account, remark, type, invoice, rate]
  def cwmoney_records
    [
      [ "120", Date.new(2026, 1, 5), 1, 1, 1, "便當", "1", ",", "1" ],
      [ "85", Date.new(2026, 1, 5), 1, 2, 2, "", "1", ",", "1" ],
      [ "300", Date.new(2026, 1, 8), 2, 3, 2, "", "1", ",", "1" ],
      [ "450", Date.new(2026, 1, 10), 3, 4, 1, "罐頭和飼料", "1", ",", "1" ],
      [ "59", Date.new(2026, 1, 12), 4, nil, 2, "", "1", "AB12345678,0000", "1" ],
      [ "20", Date.new(2026, 1, 14), 1, 1, 3, "", "1", ",", "22.5" ],
      [ "99.5", Date.new(2026, 1, 15), 1, 1, 1, "", "1", ",", "1" ],
      [ "130", Date.new(2026, 1, 20), 1, 1, 1, "x" * 70, "1", ",", "1" ],
      [ "60", Date.new(2026, 1, 25), 1, 2, 1, "", "1", ",", "1" ],
      [ "75", Date.new(2026, 1, 31), 2, 3, 1, "", "1", ",", "1" ],
      [ "30000", Date.new(2026, 1, 31), 1, nil, 1, "薪水", "2", ",", "1" ],
      [ "0", Date.new(2026, 1, 31), 1, 1, 1, "", "1", ",", "1" ]
    ]
  end

  def cwmoney_backup(records = cwmoney_records, sql: nil)
    file = Tempfile.new([ "cwmoney-", ".iDB" ])
    (@backup_files ||= []) << file
    db = SQLite3::Database.new(file.path)
    db.execute_batch(SCHEMA)
    KINDS.each_with_index { |name, i| db.execute("INSERT INTO kind_table(kindtext, sort) VALUES (?, ?)", [ name, i ]) }
    SUBS.each { db.execute("INSERT INTO kinds_table(kindid, kindstext) VALUES (?, ?)", it) }
    ACCOUNTS.each_with_index { |(name, rate), i| db.execute("INSERT INTO acc_table(acctext, accrate, accinit, accsort) VALUES (?, ?, '0', ?)", [ name, rate, i ]) }
    records.each_with_index do |(money, date, kind, sub, account, remark, type, invoice, rate), i|
      db.execute("INSERT INTO rec_table(i_money,i_date,i_kind,i_kinds,i_account,i_remark,i_item,i_create,i_type,i_photo,i_invoice,i_rate) VALUES (?,?,?,?,?,?,1,?,?,'',?,?)",
                 [ money, cwm_day(date), kind, sub, account, remark, 1_700_000_000 + i, type, invoice, rate ])
    end
    db.execute_batch(sql) if sql
    db.close
    file.path
  end

  def cwmoney_upload(path = cwmoney_backup, name: "cwmoney_ex2_db_en_20260201.iDB")
    Rack::Test::UploadedFile.new(path, "application/octet-stream", original_filename: name)
  end
end
