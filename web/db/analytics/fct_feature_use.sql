-- fct_feature_use
-- Grain: one row = one household x one day (Asia/Taipei) x one feature used that day.
-- $1 = first day, $2 = last day, $3 = the key secret (Analytics::Warehouse.secret).
-- Features the app already keeps a trace of can be rebuilt for every day since the start. Those it
-- keeps no other trace of (search, export, scan…) are counted as they happen in feature_uses, from
-- the day that went live.
-- The feature keys must be in Analytics::Warehouse::FEATURES (dim_feature).
WITH real_households AS (
  SELECT h.id,
         left(encode(sha256(convert_to($3 || ':household:' || h.id, 'UTF8')), 'hex'), 16) AS household_key
  FROM households h
  WHERE NOT EXISTS (
    SELECT 1 FROM memberships m JOIN users u ON u.id = m.user_id
    WHERE m.household_id = h.id AND u.demo)
),
uses AS (
  SELECT household_id, 'bills.add' AS feature_key, created_at AS at FROM records WHERE import_batch_id IS NULL
  UNION ALL
  SELECT household_id, 'bills.mark_paid', created_at FROM record_events WHERE action = 'marked_paid'
  UNION ALL
  SELECT household_id, 'bills.sync', created_at FROM record_events WHERE action IN ('gas_synced', 'taipower_synced', 'water_synced')
  UNION ALL
  SELECT household_id, 'bills.template', created_at FROM recurring_templates
  UNION ALL
  SELECT household_id, 'bills.import', created_at FROM import_batches WHERE undone_at IS NULL
  UNION ALL
  SELECT household_id, 'bills.resend', resent_at FROM reminder_deliveries WHERE resent_at IS NOT NULL
  UNION ALL
  SELECT household_id, 'spending.add', created_at FROM spendings WHERE spending_import_id IS NULL
  UNION ALL
  -- A row is made when the file is checked; imported_at says it was imported
  SELECT household_id, 'spending.import', imported_at FROM spending_imports WHERE imported_at IS NOT NULL AND undone_at IS NULL
  UNION ALL
  SELECT household_id, 'vehicles.fill_up', created_at FROM fill_ups WHERE fill_up_import_id IS NULL
  UNION ALL
  SELECT household_id, 'vehicles.import', imported_at FROM fill_up_imports WHERE imported_at IS NOT NULL AND undone_at IS NULL
  UNION ALL
  SELECT household_id, 'vehicles.add', created_at FROM vehicles
  UNION ALL
  SELECT s.household_id, 'supplies.used', c.counted_at FROM supply_counts c JOIN supplies s ON s.id = c.supply_id WHERE c.used_one
  UNION ALL
  -- By hand; one bought from an invoice counts as supplies.receipt
  SELECT household_id, 'supplies.buy', created_at FROM supply_purchases WHERE receipt_import_id IS NULL
  UNION ALL
  SELECT household_id, 'supplies.add', created_at FROM supplies
  UNION ALL
  SELECT household_id, 'supplies.receipt', created_at FROM receipt_imports
  UNION ALL
  SELECT household_id, 'supplies.price', created_at FROM supply_prices
  UNION ALL
  SELECT household_id, 'supplies.barcode', created_at FROM supply_barcodes
),
by_day AS (
  SELECT household_id, feature_key, (at AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Taipei')::date AS day, 1 AS n
  FROM uses
  UNION ALL
  SELECT household_id, feature_key, used_on, uses FROM feature_uses
)
INSERT INTO fct_feature_use (date_key, household_key, feature_key, uses)
SELECT to_char(d.day, 'YYYYMMDD')::int, h.household_key, d.feature_key, sum(d.n)
FROM by_day d
JOIN real_households h ON h.id = d.household_id
WHERE d.day BETWEEN $1::date AND $2::date
GROUP BY d.day, h.household_key, d.feature_key;
